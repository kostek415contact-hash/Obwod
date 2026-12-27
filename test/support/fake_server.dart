import 'dart:convert';
import 'dart:io';

/// Atrapa PocketBase z tymi samymi regułami co server/pb_migrations.
/// Prawdziwy serwer jest testowany w GitHub Actions.
class FakeServer {
  late HttpServer http;
  final records = <Map<String, dynamic>>[];
  var _clock = 0;

  String get url => 'http://127.0.0.1:${http.port}';

  Future<void> start() async {
    http = await HttpServer.bind('127.0.0.1', 0);
    http.listen(_handle);
  }

  Future<void> _handle(HttpRequest req) async {
    final text = await utf8.decodeStream(req);
    final body = text.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(text) as Map<String, dynamic>;
    final path = req.uri.path;
    Object reply = {'message': 'odmowa'};
    var status = 200;
    Map<String, dynamic> user(String role) => {
      'token': role,
      'record': {'id': 'id-$role', 'role': role},
    };
    final role = req.headers.value('authorization');
    if (path.endsWith('auth-with-password')) {
      final name = (body['identity'] as String).split('@').first;
      if (body['password'] == 'test-haslo-123') {
        reply = user(name);
      } else {
        status = 400;
      }
    } else if (role == null) {
      status = 401;
    } else if (path.endsWith('auth-refresh')) {
      reply = user(role);
    } else if (req.method == 'GET') {
      reply = {'items': _list(req.uri.queryParameters['filter'])};
    } else if (req.method == 'POST') {
      final exists = records.any(
        (r) => r['kind'] == body['kind'] && r['rid'] == body['rid'],
      );
      if (exists || !_allowed(role, body['kind'], body['deleted'])) {
        status = 400;
      } else {
        final r = {
          ...body,
          'id': 'p${++_clock}'.padLeft(15, '0'),
          'updated': _stamp(),
        };
        records.add(r);
        reply = r;
      }
    } else {
      final r = records.where((r) => r['id'] == path.split('/').last);
      if (r.isEmpty ||
          (body['rev'] as int) <= (r.first['rev'] as int) ||
          !_allowed(role, r.first['kind'], body['deleted']) ||
          (role == 'worker' && r.first['deleted'] == true)) {
        status = 404;
      } else {
        r.first.addAll({...body, 'updated': _stamp()});
        reply = r.first;
      }
    }
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(reply));
    await req.response.close();
  }

  bool _allowed(String role, Object? kind, Object? deleted) =>
      role == 'owner' ||
      (role == 'worker' &&
          (kind == 'client' || kind == 'quote') &&
          deleted == false);

  String _stamp() => '2026-01-01 00:00:${'${++_clock}'.padLeft(6, '0')}Z';

  List<Map<String, dynamic>> _list(String? filter) {
    final sorted = [...records]
      ..sort(
        (a, b) => (a['updated'] as String).compareTo(b['updated'] as String),
      );
    if (filter == null) return sorted;
    final values = RegExp('"([^"]*)"').allMatches(filter).map((m) => m[1]!);
    if (filter.startsWith('kind=')) {
      return sorted
          .where((r) => r['kind'] == values.first && r['rid'] == values.last)
          .toList();
    }
    return sorted
        .where((r) => (r['updated'] as String).compareTo(values.first) > 0)
        .toList();
  }
}
