import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:obwod/modules/sync/data/api.dart';

/// Stałe połączenie z serwerem (PocketBase realtime): serwer sam daje znać,
/// że ktoś coś zmienił. Dane pobiera potem zwykła synchronizacja.
class LiveUpdates {
  LiveUpdates(this.server, this.token, this.onChange);
  final String server;

  /// Token zmienia się po każdym odświeżeniu logowania.
  final String Function() token;
  final void Function() onChange;

  HttpClient? _client;
  bool _stopped = false;
  Timer? _retry;
  int _wait = 2;

  Future<void> start() async {
    final client = _client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse('$server/api/realtime'));
      request.followRedirects = false;
      request.headers.set('accept', 'text/event-stream');
      final response = await request.close();
      if (response.statusCode != 200) throw const HttpException('realtime');
      var event = '';
      final lines = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          // serwer sam rozłącza po 5 minutach ciszy; dłuższa oznacza, że
          // połączenie umarło po drodze
          .timeout(const Duration(minutes: 6));
      await for (final line in lines) {
        if (_stopped) return;
        if (line.startsWith('event:')) {
          event = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          if (event == 'PB_CONNECT') {
            final data = jsonDecode(line.substring(5)) as Map<String, dynamic>;
            await Api(server, token()).call(
              'POST',
              '/api/realtime',
              body: {
                'clientId': data['clientId'],
                'subscriptions': ['records/*'],
              },
            );
            _wait = 2;
            // mogło się coś zmienić, zanim się połączyliśmy
            onChange();
          } else if (event == 'records/*') {
            onChange();
          }
        }
      }
    } catch (_) {
      // brak sieci albo serwera: spróbujemy za chwilę
    } finally {
      client.close(force: true);
    }
    if (_stopped || _client != client) return;
    _retry = Timer(Duration(seconds: _wait), start);
    if (_wait < 60) _wait *= 2;
  }

  void stop() {
    _stopped = true;
    _retry?.cancel();
    _client?.close(force: true);
  }
}
