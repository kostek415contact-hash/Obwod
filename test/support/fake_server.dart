import 'dart:convert';
import 'dart:io';

/// Atrapa PocketBase z tymi samymi regułami co server/pb_migrations.
/// Prawdziwy serwer jest testowany w GitHub Actions.
class FakeServer {
  late HttpServer http;
  final records = <Map<String, dynamic>>[];
  final files = <Map<String, dynamic>>[];
  final editing = <Map<String, dynamic>>[];
  final users = <String, Map<String, dynamic>>{
    for (final r in ['owner', 'worker', 'viewer'])
      r: {
        'id': 'id-$r',
        'email': '$r@test.pl',
        'password': 'test-haslo-123',
        'role': r,
        'can_prices': false,
        'can_delete': false,
      },
  };
  var _clock = 0;

  /// Otwarte połączenia realtime i te, które poprosiły o zmiany rekordów.
  final _live = <String, HttpResponse>{};
  final subscribed = <String>{};

  void _event(HttpResponse to, String name, Object data) {
    to.write('event:$name\ndata:${jsonEncode(data)}\n\n');
    to.flush().ignore();
  }

  void _changed(Map<String, dynamic> record) {
    for (final id in subscribed) {
      _event(_live[id]!, 'records/*', {'record': record});
    }
  }

  String get url => 'http://127.0.0.1:${http.port}';

  Future<void> start() async {
    http = await HttpServer.bind('127.0.0.1', 0);
    http.listen(_handle);
  }

  Future<void> _handle(HttpRequest req) async {
    final raw = await req.fold<List<int>>([], (all, part) => all..addAll(part));
    final path = req.uri.path;
    if (path == '/api/realtime' && req.method == 'GET') {
      final id = 'c${_live.length + 1}';
      _live[id] = req.response..bufferOutput = false;
      req.response.headers.set(
        'content-type',
        'text/event-stream; charset=utf-8',
      );
      _event(req.response, 'PB_CONNECT', {'clientId': id});
      return;
    }
    if (path.startsWith('/api/files/') && !path.endsWith('token')) {
      final file = files
          .where((f) => f['id'] == path.split('/')[4])
          .firstOrNull;
      if (file == null || req.uri.queryParameters['token'] != 'plik') {
        req.response.statusCode = 404;
      } else {
        req.response.add(file['bytes'] as List<int>);
      }
      await req.response.close();
      return;
    }
    final multipart =
        req.headers.contentType?.mimeType == 'multipart/form-data';
    final body = raw.isEmpty || multipart
        ? <String, dynamic>{}
        : jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
    Object reply = {'message': 'odmowa'};
    var status = 200;
    Map<String, dynamic> session(Map<String, dynamic> u) => {
      'token': u['id'],
      'record': u,
    };
    final token = req.headers.value('authorization');
    final me = users.values.where((u) => u['id'] == token).firstOrNull;
    final role = me?['role'] as String?;
    if (path.endsWith('auth-with-password')) {
      final u = users.values.where(
        (u) =>
            u['email'] == body['identity'] && u['password'] == body['password'],
      );
      if (u.isEmpty) {
        status = 400;
      } else {
        reply = session(u.first);
      }
    } else if (me == null &&
        users.isEmpty &&
        req.method == 'POST' &&
        path.endsWith('/users/records') &&
        body['role'] == 'owner') {
      reply = users['owner'] = {...body, 'id': 'id-owner', 'can_prices': false};
    } else if (me == null &&
        req.method == 'POST' &&
        path.endsWith('/users/records')) {
      status = 400;
    } else if (me == null) {
      status = 401;
    } else if (path == '/api/realtime') {
      subscribed.add(body['clientId'] as String);
      reply = <String, dynamic>{};
    } else if (path.endsWith('auth-refresh')) {
      reply = session(me);
    } else if (path == '/api/files/token') {
      reply = {'token': 'plik'};
    } else if (path.contains('/photos/')) {
      if (req.method == 'GET') {
        final filter = req.uri.queryParameters['filter']!;
        reply = {
          'items': [
            for (final f in files)
              if (filter.contains(f['rid'] as String))
                {'id': f['id'], 'rid': f['rid'], 'file': 'x.png'},
          ],
        };
      } else {
        // latin1 zachowuje bajty jeden do jednego
        final text = latin1.decode(raw);
        final rid = RegExp(r'name="rid"\r\n\r\n([0-9a-f]+)')
            .firstMatch(text)![1]!;
        final start = text.indexOf('\r\n\r\n', text.indexOf('filename=')) + 4;
        final end = text.lastIndexOf('\r\n--');
        if (role == 'viewer' || files.any((f) => f['rid'] == rid)) {
          status = 400;
        } else {
          final file = {
            'id': 'f${++_clock}',
            'rid': rid,
            'bytes': raw.sublist(start, end),
          };
          files.add(file);
          reply = {'id': file['id']};
        }
      }
    } else if (path.contains('/editing/')) {
      final id = path.split('/').last;
      final now = DateTime.now().toUtc().toIso8601String();
      final found = editing.where((e) => e['id'] == id).firstOrNull;
      if (req.method == 'GET') {
        final filter = req.uri.queryParameters['filter']!;
        final v = RegExp('"([^"]*)"').allMatches(filter).map((m) => m[1]!);
        reply = {
          'items': [
            for (final e in editing)
              if (e['kind'] == v.first && e['rid'] == v.elementAt(1)) e,
          ],
        };
      } else if (req.method == 'POST') {
        final same = editing.any(
          (e) =>
              ['kind', 'rid', 'device', 'user'].every((k) => e[k] == body[k]),
        );
        if (same || body['user'] != me['id'] || role == 'viewer') {
          status = 400;
        } else {
          final e = {...body, 'id': 'e${++_clock}', 'updated': now};
          editing.add(e);
          reply = e;
        }
      } else if (found == null || found['user'] != me['id']) {
        status = 404;
      } else if (req.method == 'DELETE') {
        editing.remove(found);
        reply = {};
      } else {
        found.addAll({...body, 'updated': now});
        reply = found;
      }
    } else if (path.contains('/users/')) {
      final id = path.split('/').last;
      final other = users.entries.where((e) => e.value['id'] == id);
      if (req.method == 'GET') {
        reply = {
          'items': role == 'owner' ? users.values.toList() : [me],
        };
      } else if (role != 'owner' || id == me['id']) {
        status = 403;
      } else if (req.method == 'POST') {
        final k = 'u${++_clock}';
        reply = users[k] = {...body, 'id': 'id-$k'};
      } else if (other.isEmpty) {
        status = 404;
      } else if (req.method == 'DELETE') {
        users.remove(other.first.key);
        reply = {};
      } else {
        other.first.value.addAll(body);
        reply = other.first.value;
      }
    } else if (req.method == 'GET') {
      reply = {
        'items': [
          for (final r in _list(req.uri.queryParameters['filter']))
            if (_sees(me, r)) r,
        ],
      };
    } else if (req.method == 'POST') {
      final exists = records.any(
        (r) => r['kind'] == body['kind'] && r['rid'] == body['rid'],
      );
      if (exists ||
          !_allowed(me, body['kind'], body['deleted']) && role != 'owner' ||
          !_draftOnly(me, body['kind'], body['data'])) {
        status = 400;
      } else {
        final r = {
          ...body,
          'id': 'p${++_clock}'.padLeft(15, '0'),
          'updated': _stamp(),
        };
        records.add(r);
        reply = r;
        _changed(r);
      }
    } else {
      final r = records.where((r) => r['id'] == path.split('/').last);
      if (r.isEmpty ||
          (body['rev'] as int) <= (r.first['rev'] as int) ||
          !(_allowed(me, r.first['kind'], body['deleted']) ||
              _ownJob(me, r.first, body)) ||
          !_draftOnly(me, r.first['kind'], body['data']) ||
          !_draftOnly(me, r.first['kind'], r.first['data']) ||
          (me['can_delete'] != true &&
              role == 'worker' &&
              r.first['deleted'] == true)) {
        status = 404;
      } else {
        r.first.addAll({...body, 'updated': _stamp()});
        reply = r.first;
        _changed(r.first);
      }
    }
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(reply));
    await req.response.close();
  }

  bool _sees(Map<String, dynamic> u, Map<String, dynamic> r) =>
      (r['kind'] != 'payment' || u['role'] == 'owner') &&
      (r['kind'] != 'job' ||
          u['role'] != 'worker' ||
          (r['data'] as Map)['worker'] == u['email']);

  bool _draftOnly(Map<String, dynamic> u, Object? kind, Object? data) =>
      u['role'] != 'worker' ||
      kind != 'quote' ||
      (data is Map &&
          data['draft'] == 1 &&
          data['discount_percent'] == 0 &&
          data['discount_amount'] == 0);

  bool _ownJob(
    Map<String, dynamic> u,
    Map<String, dynamic> r,
    Map<String, dynamic> body,
  ) =>
      u['role'] == 'worker' &&
      r['kind'] == 'job' &&
      (r['data'] as Map)['worker'] == u['email'] &&
      (body['data'] as Map)['worker'] == u['email'] &&
      body['deleted'] == false;

  bool _allowed(Map<String, dynamic> u, Object? kind, Object? deleted) =>
      u['role'] == 'owner' ||
      (u['role'] == 'worker' &&
          (kind == 'client' ||
              kind == 'quote' ||
              kind == 'photo' ||
              kind == 'protocol' ||
              kind == 'shopping' ||
              kind == 'visit' ||
              kind == 'board' ||
              kind == 'stock' ||
              (kind == 'item' && u['can_prices'] == true)) &&
          (deleted == false || u['can_delete'] == true));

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
