import 'dart:convert';
import 'dart:io';

import 'package:obwod/modules/users/data/access.dart';

/// Atrapa PocketBase z tymi samymi regułami co server/pb_migrations.
/// Prawdziwy serwer jest testowany w GitHub Actions.
class FakeServer {
  late HttpServer http;
  final changes = <Map<String, dynamic>>[];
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

  void _changed() {
    for (final id in subscribed) {
      _event(_live[id]!, 'changes/*', <String, dynamic>{});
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
    } else if (path == '/api/batch') {
      final all = [
        for (final r in body['requests'] as List)
          (r as Map)['body'] as Map<String, dynamic>,
      ];
      final before = changes.length;
      if (all.every((c) => _append(me, c))) {
        // jak PocketBase: lista wyników
        reply = [
          for (final _ in all) {'status': 200},
        ];
        _changed();
      } else {
        changes.length = before; // paczka w całości albo wcale
        status = 400;
      }
    } else if (path.contains('/changes/') && req.method == 'GET') {
      final filter = req.uri.queryParameters['filter']!;
      final wanted = filter.split(RegExp('[=>]')).last.replaceAll("'", '');
      final page = int.parse(req.uri.queryParameters['perPage'] ?? '500');
      reply = {
        'items': [
          for (final c in changes)
            if (filter.startsWith('cid')
                ? c['cid'] == wanted
                : (c['seq'] as int) > int.parse(wanted))
              if (_sees(me, c)) c,
        ].take(page).toList(),
      };
    } else {
      status = 404;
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

  /// Stan rekordu policzony ze zmian, jak tabela changes_state.
  ({
    bool exists,
    String creator,
    String client,
    String worker,
    String draft,
    bool deleted,
    bool approved,
  })
  _state(Object? kind, Object? rid) {
    final own = changes.where((c) => c['kind'] == kind && c['rid'] == rid);
    String current(List<String> path) {
      final field = jsonEncode(path.length == 1 && path[0] == '0' ? [0] : path);
      final found = own.where((c) => c['field'] == field).toList()
        ..sort((a, b) => (a['hlc'] as String).compareTo(b['hlc'] as String));
      return found.isEmpty ? '' : found.last['value'] as String;
    }

    String text(List<String> path) {
      final v = current(path);
      return v.isEmpty ? '' : '${jsonDecode(v) ?? ''}';
    }

    return (
      exists: own.isNotEmpty,
      creator: own.isEmpty ? '' : own.first['author'] as String,
      client: kind == 'client' ? '$rid' : text(['client_id']),
      worker: text(['worker']),
      draft: current(['draft']),
      deleted: current(['0']) == 'true',
      approved: current(['data', 'protocolState']) == '"approved"',
    );
  }

  static const _bound = {
    'client',
    'quote',
    'protocol',
    'board',
    'visit',
    'photo',
    'shopping',
  };

  /// Jak kolumna audience: kto widzi rekord przy „tylko moi klienci”.
  bool _isMine(Map<String, dynamic> u, Object? kind, Object? rid) {
    if (!(_perms(u)?.contains('client.mine') ?? false)) return true;
    if (!_bound.contains(kind)) return true;
    final me = u['email'];
    final s = _state(kind, rid);
    if (s.client.isEmpty || s.creator == me) return true;
    final jobs = {
      for (final c in changes)
        if (c['kind'] == 'job') c['rid'],
    };
    return jobs.any((id) {
          final j = _state('job', id);
          return !j.deleted && j.worker == me && j.client == s.client;
        }) ||
        _state('client', s.client).creator == me;
  }

  bool _sees(Map<String, dynamic> u, Map<String, dynamic> c) {
    final kind = c['kind'], p = _perms(u);
    final mine = kind != 'job' || _state(kind, c['rid']).worker == u['email'];
    if (u['role'] == 'owner') return true;
    if (u['role'] == 'viewer') return kind != 'payment';
    if (!_isMine(u, kind, c['rid'])) return false;
    if (p == null) return kind != 'payment' && mine;
    if (kind == 'company') return true;
    if (kind == 'photo') {
      return ['client', 'job', 'protocol'].any((a) => p.contains('$a.view'));
    }
    return p.contains('${_area[kind]}.view') && (mine || p.contains('job.all'));
  }

  /// Jak wyzwalacz changes_guard.
  bool _allows(Map<String, dynamic> u, Map<String, dynamic> c) {
    final kind = c['kind'] as String, field = c['field'] as String;
    final value = c['value'] as String, p = _perms(u), me = u['email'];
    if (c['author'] != me) return false;
    if (u['role'] == 'owner') return true;
    if (u['role'] != 'worker') return false;
    final s = _state(kind, c['rid']);
    if (s.exists && !_isMine(u, kind, c['rid'])) return false;
    final removes = field == '[0]' && (value == 'true' || s.deleted);
    final workerField = field == '["worker"]';
    final keepsMine = !workerField || value == jsonEncode(me);
    final owns = s.worker == me;
    if (kind == 'quote' && !(p?.contains('quote.full') ?? false)) {
      final draft = field == '["draft"]'
          ? value == '1' && (!s.exists || s.draft == '1')
          : s.draft == '1';
      final discount =
          (field == '["discount_percent"]' || field == '["discount_amount"]') &&
          value != '0' &&
          value.isNotEmpty;
      if (!draft || discount) return false;
    }
    if (kind == 'protocol' && !(p?.contains('protocol.approve') ?? false)) {
      if (s.approved ||
          field == '[2]' ||
          (field == '["data","protocolState"]' && value == '"approved"')) {
        return false;
      }
    }
    if (p == null) {
      if (kind == 'company' || kind == 'payment') return false;
      if (kind == 'item' && u['can_prices'] != true) return false;
      if (kind == 'job' && !(s.exists && owns && keepsMine && !removes)) {
        return false;
      }
      return !removes || kind == 'shopping' || u['can_delete'] == true;
    }
    final photo =
        p.contains('client.edit') ||
        p.contains('protocol.edit') ||
        p.contains('job.view');
    if (kind == 'photo') {
      return photo && (!removes || p.contains('client.delete'));
    }
    if (kind == 'job') {
      final ownJob = workerField
          ? value == jsonEncode(me) && (!s.exists || owns)
          : owns;
      final create =
          p.contains('job.edit') && (p.contains('job.all') || ownJob) ||
          p.contains('job.view') && s.exists && owns && keepsMine && !removes;
      return create && (!removes || p.contains('job.delete'));
    }
    if (!p.contains('${_area[kind]}.edit')) return false;
    return !removes ||
        kind == 'shopping' ||
        p.contains('${_area[kind]}.delete');
  }

  bool _append(Map<String, dynamic> u, Map<String, dynamic> c) {
    if (changes.any((x) => x['cid'] == c['cid']) || !_allows(u, c)) {
      return false;
    }
    changes.add({...c, 'seq': changes.isEmpty ? 1 : changes.last['seq'] + 1});
    return true;
  }
}
