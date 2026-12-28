import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:obwod/core/app.dart';
import 'package:obwod/modules/sync/data/api.dart';

/// Model uruchamiany przez Ollamę na własnym komputerze. Dane nie wychodzą
/// poza sieć domową i VPN.
class Ollama {
  Ollama(this.server, this.model);

  /// Ustawienia tego urządzenia.
  Ollama.of(AppData app)
    : this(app.settings.get('aiServer'), app.settings.get('aiModel'));

  final String server, model;

  static const defaultServer = 'http://127.0.0.1:11434';
  static const defaultModel = 'qwen2.5vl:7b';

  bool get ready => server.isNotEmpty && model.isNotEmpty;

  /// Ollama nie ma haseł, więc wolno łączyć się tylko z siecią lokalną.
  static String normalize(String input) {
    final address = normalizeServer(input);
    final u = Uri.parse(address);
    if (!isLocalHost(u.host)) {
      throw const FormatException(
        'Podaj adres komputera w sieci domowej, np. 192.168.1.10:11434.',
      );
    }
    return u.hasPort ? address : '$address:11434';
  }

  Future<Map<String, dynamic>> _call(
    String path,
    Object? body,
    Duration limit,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      return await () async {
        final url = Uri.parse('$server$path');
        final request = body == null
            ? await client.getUrl(url)
            : await client.postUrl(url);
        if (body != null) {
          request.headers.contentType = ContentType.json;
          request.add(utf8.encode(jsonEncode(body)));
        }
        final response = await request.close();
        final text = await utf8.decoder.bind(response).join();
        if (response.statusCode == 404 && text.contains('model')) {
          throw AiException(
            'Na komputerze nie ma modelu $model. Pobierz go poleceniem: '
            'ollama pull $model',
          );
        }
        if (response.statusCode != 200) {
          throw AiException('Ollama: błąd ${response.statusCode}. $text');
        }
        return jsonDecode(text) as Map<String, dynamic>;
      }().timeout(limit);
    } on SocketException {
      throw AiException(
        'Nie ma połączenia z $server. Sprawdź, czy komputer jest włączony, '
        'Ollama działa i telefon jest w domu albo na VPN.',
      );
    } on TimeoutException {
      throw AiException('Model nie odpowiedział na czas.');
    } on FormatException {
      throw AiException('Niezrozumiała odpowiedź serwera.');
    } finally {
      client.close(force: true);
    }
  }

  /// Modele pobrane na komputerze.
  Future<List<String>> models() async {
    final r = await _call('/api/tags', null, const Duration(seconds: 10));
    return [
      for (final m in (r['models'] as List? ?? []))
        if (m is Map && m['name'] is String) m['name'] as String,
    ];
  }

  /// Jedno pytanie. Ze [schema] odpowiedź jest obiektem JSON o tym kształcie.
  Future<String> ask(
    String system,
    String prompt, {
    List<int>? image,
    Map<String, dynamic>? schema,
  }) async {
    if (!ready)
      throw AiException('Ustaw najpierw adres i model w Ustawieniach.');
    final r = await _call('/api/chat', {
      'model': model,
      'stream': false,
      'format': ?schema,
      'options': {'temperature': 0, 'num_ctx': 8192},
      'messages': [
        {'role': 'system', 'content': system},
        {
          'role': 'user',
          'content': prompt,
          if (image != null) 'images': [base64Encode(image)],
        },
      ],
    }, const Duration(minutes: 5));
    final message = r['message'];
    final content = message is Map ? message['content'] : null;
    if (content is! String || content.trim().isEmpty) {
      throw AiException('Model nie dał odpowiedzi.');
    }
    return content.trim();
  }
}

class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Obiekt JSON z odpowiedzi modelu.
Map<String, dynamic> parseAnswer(String text) {
  try {
    final v = jsonDecode(text);
    if (v is Map<String, dynamic>) return v;
  } on FormatException {
    // poniżej wspólny komunikat
  }
  throw AiException(
    'Model odpowiedział nie tak, jak trzeba. Spróbuj ponownie.',
  );
}
