import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Porty, na których stoi serwer Obwodu (8080: instalacja community-scripts,
/// 8091: dane testowe).
const serverPorts = [8090, 8080, 8091];

/// Adres serwera, który odpowiada jak PocketBase, albo null.
Future<String?> probeServer(
  String host,
  int port, {
  Duration timeout = const Duration(milliseconds: 900),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client
        .get(host, port, '/api/health')
        .timeout(timeout);
    final response = await request.close().timeout(timeout);
    final text = await utf8.decodeStream(response).timeout(timeout);
    final json = jsonDecode(text);
    final ok = response.statusCode == 200 && json is Map && json['code'] == 200;
    return ok ? 'http://$host:$port' : null;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Przeszukuje podsieć /24 każdego z [own] adresów tego urządzenia.
Future<List<String>> findServers(
  List<String> own, {
  List<int> ports = serverPorts,
  void Function(int percent)? progress,
  Future<String?> Function(String host, int port) probe = probeServer,
}) async {
  final targets = <(String, int)>[];
  final seen = <String>{};
  // dwie sieci wystarczą: dom i ewentualnie druga karta
  for (final address in own.take(2)) {
    final base = address.substring(0, address.lastIndexOf('.'));
    if (!seen.add(base)) continue;
    for (var i = 1; i < 255; i++) {
      for (final port in ports) {
        targets.add(('$base.$i', port));
      }
    }
  }
  final found = <String>[];
  var next = 0, done = 0, shown = -1;
  Future<void> worker() async {
    while (next < targets.length) {
      final (host, port) = targets[next++];
      final url = await probe(host, port);
      if (url != null) found.add(url);
      final percent = ++done * 100 ~/ targets.length;
      if (percent != shown) progress?.call(shown = percent);
    }
  }

  await Future.wait([for (var i = 0; i < 48; i++) worker()]);
  return found..sort();
}
