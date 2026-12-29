import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

/// http tylko w sieci domowej i przez VPN; poza nią wymagane https.
String normalizeServer(String input) {
  var s = input.trim();
  if (!s.contains('://')) s = 'http://$s';
  final u = Uri.tryParse(s);
  if (u == null || u.host.isEmpty || !['http', 'https'].contains(u.scheme)) {
    throw const FormatException('Niepoprawny adres serwera.');
  }
  if (u.scheme == 'http' && !isLocalHost(u.host)) {
    throw const FormatException(
      'Adres spoza sieci domowej wymaga https (albo użyj VPN i adresu 192.168…).',
    );
  }
  return u.origin;
}

bool isLocalHost(String host) {
  if (host == 'localhost' ||
      host.endsWith('.local') ||
      host.endsWith('.lan') ||
      host.endsWith('.home.arpa') ||
      // nazwy i adresy Tailscale: ruch szyfruje sam VPN
      host.endsWith('.ts.net')) {
    return true;
  }
  final ip = InternetAddress.tryParse(host);
  if (ip == null || ip.type != InternetAddressType.IPv4) return false;
  final b = ip.rawAddress;
  return b[0] == 10 ||
      b[0] == 127 ||
      (b[0] == 100 && b[1] >= 64 && b[1] < 128) ||
      (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
      (b[0] == 192 && b[1] == 168);
}

/// Minimalny klient PocketBase.
class Api {
  Api(this.server, [this.token]);
  final String server;
  String? token;

  /// O ile zegar tego urządzenia wyprzedza zegar serwera (ms), z ostatniej
  /// odpowiedzi z nagłówkiem „date”.
  int? skew;

  Future<Map<String, dynamic>> call(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) => _send(
    method,
    path,
    query: query,
    type: body == null ? null : ContentType.json.toString(),
    bytes: body == null ? null : utf8.encode(jsonEncode(body)),
  ).then(_json);

  /// Formularz z jednym plikiem.
  Future<void> upload(
    String path,
    Map<String, String> fields,
    String fileField,
    String fileName,
    File file,
  ) async {
    final boundary = 'obwod-${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder();
    void add(String s) => body.add(utf8.encode(s));
    for (final f in fields.entries) {
      add(
        '--$boundary\r\ncontent-disposition: form-data; name="${f.key}"'
        '\r\n\r\n${f.value}\r\n',
      );
    }
    add(
      '--$boundary\r\ncontent-disposition: form-data; name="$fileField"; '
      'filename="$fileName"\r\ncontent-type: application/octet-stream\r\n\r\n',
    );
    body.add(await file.readAsBytes());
    add('\r\n--$boundary--\r\n');
    _json(
      await _send(
        'POST',
        path,
        type: 'multipart/form-data; boundary=$boundary',
        bytes: body.takeBytes(),
        timeout: const Duration(minutes: 3),
      ),
    );
  }

  Future<List<int>> download(String path, Map<String, String> query) async {
    final r = await _send(
      'GET',
      path,
      query: query,
      timeout: const Duration(minutes: 3),
    );
    if (r.status != 200) throw ApiException(r.status, 'Błąd ${r.status}');
    return r.bytes;
  }

  Map<String, dynamic> _json(({int status, List<int> bytes}) r) {
    final text = utf8.decode(r.bytes);
    final json = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    if (r.status == 429) {
      throw ApiException(429, 'Za dużo prób. Odczekaj minutę.');
    }
    // wysyłka paczkami odpowiada listą
    if (r.status < 300 && json is List) return {'items': json};
    if (r.status >= 300 || json is! Map<String, dynamic>) {
      final message = json is Map ? json['message'] : null;
      throw ApiException(
        r.status,
        '${message ?? 'Błąd serwera'} (${r.status})',
      );
    }
    return json;
  }

  Future<({int status, List<int> bytes})> _send(
    String method,
    String path, {
    Map<String, String>? query,
    String? type,
    List<int>? bytes,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final uri = Uri.parse('$server$path').replace(queryParameters: query);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      return await () async {
        final request = await client.openUrl(method, uri);
        // token nie może trafić pod inny adres
        request.followRedirects = false;
        if (token != null) request.headers.set('authorization', token!);
        if (bytes != null) {
          request.headers.set('content-type', type!);
          request.contentLength = bytes.length;
          request.add(bytes);
        }
        final response = await request.close();
        final stamp = response.headers.date;
        if (stamp != null) {
          skew = DateTime.now().difference(stamp).inMilliseconds;
        }
        final data = BytesBuilder();
        await response.forEach(data.add);
        return (status: response.statusCode, bytes: data.takeBytes());
      }().timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }
}
