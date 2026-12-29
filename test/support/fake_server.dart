import 'dart:convert';
import 'dart:io';

import 'package:obwod/modules/users/data/access.dart';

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
        'password': 'test-haslo-12345',
        'role': r,
        'can_prices': false,
        'can_delete': false,
        'perms': '',
        'blocked': false,
      },
  };
  final groups = <Map<String, dynamic>>[];
  final devices = <Map<String, dynamic>>[];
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
      if (u.isEmpty || u.first['blocked'] == true) {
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
    } else if (me['blocked'] == true) {
      status = 403;
    } else if (path.contains('/devices/')) {
      final id = path.split('/').last;
      if (req.method == 'GET') {
        final filter = req.uri.queryParameters['filter'] ?? '';
        final v = [
          for (final m in RegExp('"([^"]*)"').allMatches(filter)) m[1]!,
        ];
        reply = {
          'items': [
            for (final d in devices)
              if ((role == 'owner' || d['user'] == me['id']) &&
                  (v.isEmpty || (d['user'] == v[0] && d['device'] == v[1])))
                d,
          ],
        };
      } else if (req.method == 'POST') {
        final d = {
          ...body,
          'id': 'd${++_clock}',
          'seen': DateTime.now().toUtc().toIso8601String(),
        };
        devices.add(d);
        reply = d;
      } else if (req.method == 'DELETE') {
        devices.removeWhere((d) => d['id'] == id);
        reply = {};
      } else {
        final d = devices.firstWhere((d) => d['id'] == id)..addAll(body);
        reply = d;
      }
    } else if (path.contains('/groups/')) {
      final id = path.split('/').last;
      final found = groups.where((g) => g['id'] == id);
      if (role != 'owner') {
        status = 403;
      } else if (req.method == 'GET') {
        reply = {'items': groups};
      } else if (req.method == 'POST') {
        final g = {...body, 'id': 'g${++_clock}'};
        groups.add(g);
        reply = g;
      } else if (found.isEmpty) {
        status = 404;
      } else if (req.method == 'DELETE') {
        groups.remove(found.first);
        reply = {};
      } else {
        found.first.addAll(body);
        reply = found.first;
      }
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
      } else if (req.method == 'PATCH' &&
          id == me['id'] &&
          body['oldPassword'] == me['password']) {
        me['password'] = body['password'];
        reply = me;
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
            if (_sees(me, r) && _isMine(me, r)) r,
        ],
      };
    } else if (req.method == 'POST') {
      final exists = records.any(
        (r) => r['kind'] == body['kind'] && r['rid'] == body['rid'],
      );
      if (exists || !_canCreate(me, body) || !_unlocked(me, null, body)) {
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
          !_canUpdate(me, r.first, body) ||
          !_unlocked(me, r.first, body)) {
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

  /// Puste dla właściciela, podglądu i pracownika bez zapisanych uprawnień.
  static Set<String>? _perms(Map<String, dynamic> u) =>
      u['role'] == 'worker' && (u['perms'] as String? ?? '').isNotEmpty
      ? decodePerms(u['perms'] as String)
      : null;

  static const _area = {
    'client': 'client',
    'visit': 'client',
    'quote': 'quote',
    'item': 'item',
    'job': 'job',
    'protocol': 'protocol',
    'preset': 'protocol',
    'board': 'board',
    'stock': 'stock',
    'shopping': 'shopping',
    'payment': 'payment',
  };

  /// Jak w 1799800000_mine.js.
  bool _isMine(Map<String, dynamic> u, Map<String, dynamic> r) {
    final me = u['email'];
    if (!(_perms(u)?.contains('client.mine') ?? false)) return true;
    const bound = {'quote', 'protocol', 'board', 'visit', 'photo', 'shopping'};
    bool job(Object? id) => records.any(
      (j) =>
          j['kind'] == 'job' &&
          j['deleted'] == false &&
          (j['data'] as Map)['worker'] == me &&
          (j['data'] as Map)['client_id'] == id,
    );
    if (r['kind'] == 'client') return r['creator'] == me || job(r['rid']);
    if (!bound.contains(r['kind'])) return true;
    final client = (r['data'] as Map)['client_id'];
    return r['creator'] == me ||
        client == null ||
        client == '' ||
        job(client) ||
        records.any(
          (c) =>
              c['kind'] == 'client' && c['creator'] == me && c['rid'] == client,
        );
  }

  bool _sees(Map<String, dynamic> u, Map<String, dynamic> r) {
    final kind = r['kind'], p = _perms(u);
    final mine = kind != 'job' || (r['data'] as Map)['worker'] == u['email'];
    if (u['role'] == 'owner') return true;
    if (u['role'] == 'viewer') return kind != 'payment';
    if (p == null) return kind != 'payment' && mine;
    if (kind == 'company') return true;
    if (kind == 'photo') {
      return ['client', 'job', 'protocol'].any((a) => p.contains('$a.view'));
    }
    return p.contains('${_area[kind]}.view') && (mine || p.contains('job.all'));
  }

  bool _draft(Object? data) =>
      data is Map &&
      data['draft'] == 1 &&
      data['discount_percent'] == 0 &&
      data['discount_amount'] == 0;

  bool _photo(Set<String> p) =>
      p.contains('client.edit') ||
      p.contains('protocol.edit') ||
      p.contains('job.view');

  /// Jak w 1799700000_approval.js.
  static bool _unlocked(
    Map<String, dynamic> u,
    Map<String, dynamic>? r,
    Map<String, dynamic> body,
  ) {
    if ((r ?? body)['kind'] != 'protocol' || u['role'] == 'owner') return true;
    if (_perms(u)?.contains('protocol.approve') ?? false) return true;
    bool approved(Object? data) =>
        data is Map && '${data['data']}'.contains('"protocolState":"approved"');
    return !approved(r?['data']) && !approved(body['data']);
  }

  bool _canCreate(Map<String, dynamic> u, Map<String, dynamic> body) {
    final kind = body['kind'], p = _perms(u);
    if (u['role'] == 'owner') return true;
    if (u['role'] != 'worker' || body['deleted'] != false) return false;
    if (p == null) {
      return const {
                'client',
                'quote',
                'photo',
                'protocol',
                'shopping',
                'visit',
                'board',
                'stock',
                'preset',
              }.contains(kind) &&
              (kind != 'quote' || _draft(body['data'])) ||
          kind == 'item' && u['can_prices'] == true;
    }
    if (kind == 'photo') return _photo(p);
    if (!p.contains('${_area[kind]}.edit')) return false;
    if (kind == 'quote')
      return p.contains('quote.full') || _draft(body['data']);
    if (kind == 'job') {
      return p.contains('job.all') ||
          (body['data'] as Map)['worker'] == u['email'];
    }
    return true;
  }

  bool _canUpdate(
    Map<String, dynamic> u,
    Map<String, dynamic> r,
    Map<String, dynamic> body,
  ) {
    final kind = r['kind'], p = _perms(u);
    if (u['role'] == 'owner') return true;
    if (u['role'] != 'worker') return false;
    final live = r['deleted'] == false && body['deleted'] == false;
    final mine =
        kind == 'job' &&
        (r['data'] as Map)['worker'] == u['email'] &&
        (body['data'] as Map)['worker'] == u['email'];
    if (p == null) {
      if (kind == 'shopping' || mine && live) return true;
      if (kind == 'job' || kind == 'payment' || kind == 'company') return false;
      if (kind == 'item' && u['can_prices'] != true) return false;
      if (kind == 'quote' && !(_draft(r['data']) && _draft(body['data']))) {
        return false;
      }
      return u['can_delete'] == true || live;
    }
    if (kind == 'shopping') return p.contains('shopping.edit');
    if (kind == 'photo') {
      return _photo(p) && (live || p.contains('client.delete'));
    }
    final area = _area[kind];
    final keep = live || p.contains('$area.delete');
    if (kind == 'job') {
      return p.contains('job.view') && mine && live ||
          p.contains('job.edit') && keep && (p.contains('job.all') || mine);
    }
    return p.contains('$area.edit') &&
        keep &&
        (kind != 'quote' ||
            p.contains('quote.full') ||
            _draft(r['data']) && _draft(body['data']));
  }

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
