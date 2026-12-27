import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../core/database.dart';
import '../photos/photo_sync.dart';
import '../settings/settings.dart';
import 'api.dart';
import 'documents.dart';
import 'merge.dart';

/// Tyle usunięć naraz wymaga potwierdzenia.
const deleteLimit = 10;

const _records = '/api/collections/records/records';
const _users = '/api/collections/users';

class Conflict {
  Conflict(this.id, this.kind, this.rid, this.doc, this.reason, this.at);
  final int id, at;
  final String kind, rid, reason;
  final Doc doc;
  String get title => doc.deleted
      ? 'usunięcie'
      : '${doc.data['name'] ?? doc.data['title'] ?? doc.data['value'] ?? doc.data['text'] ?? ''}';
}

class SyncResult {
  int received = 0, sent = 0, conflicts = 0, skipped = 0;
  int files = 0, failedFiles = 0;

  /// Dokumenty połączone ze zmianami z innego urządzenia.
  int merged = 0;

  /// Usunięcia wstrzymane do potwierdzenia przez użytkownika.
  int held = 0;

  /// Zmiany z serwera czekają, aż użytkownik skończy edycję.
  bool deferred = false;
  @override
  String toString() => [
    'Pobrane: $received',
    'wysłane: $sent',
    if (merged > 0) 'połączone: $merged',
    if (conflicts > 0) 'konflikty: $conflicts',
    if (skipped > 0) 'niewysłane: $skipped',
    if (files > 0) 'zdjęcia: $files',
    if (failedFiles > 0)
      'zdjęcia nieprzesłane: $failedFiles (czy serwer jest zaktualizowany?)',
    if (held > 0) 'usunięcia do potwierdzenia: $held',
    if (deferred) 'pobieranie po zakończeniu edycji',
  ].join(', ');
}

/// Logowanie i synchronizacja. Stan trzymany w bazie programu.
class Sync {
  Sync(this.db, this.directory) : _settings = SettingsRepo(db);
  final Database db;
  final String directory;
  final SettingsRepo _settings;

  String get server => _settings.get('sync.server');
  String get email => _settings.get('sync.email');
  String get role => _settings.get('sync.role');
  bool get isWorker => role == 'worker';
  String get userId => _settings.get('sync.account').split(' ').last;

  /// Losowy znak tego urządzenia.
  String get device {
    if (_settings.get('sync.device').isEmpty) {
      _settings.set('sync.device', newId());
    }
    return _settings.get('sync.device');
  }

  bool get loggedIn => _settings.get('sync.token').isNotEmpty;

  /// Serwer ma migrację z zarządzaniem kontami.
  bool get managesUsers => _settings.get('sync.users') == '1';
  Api get api => Api(server, _settings.get('sync.token'));

  /// Zakłada pierwsze konto na pustym serwerze i od razu się loguje.
  Future<void> createOwner(
    String address,
    String email,
    String password,
  ) async {
    try {
      await Api(normalizeServer(address)).call(
        'POST',
        '$_users/records',
        body: {
          'email': email.trim(),
          'password': password,
          'passwordConfirm': password,
          'role': 'owner',
        },
      );
    } on ApiException catch (e) {
      if (e.status != 400 && e.status != 403) rethrow;
      throw const FormatException(
        'Konto nie powstało. Jeśli na serwerze są już konta, zaloguj się. '
        'Jeśli to nowy serwer, sprawdź e-mail i czy serwer ma już '
        'aktualizację.',
      );
    }
    await login(address, email, password);
  }

  Future<void> login(String address, String identity, String password) async {
    final url = normalizeServer(address);
    final r = await Api(url).call(
      'POST',
      '$_users/auth-with-password',
      body: {'identity': identity.trim(), 'password': password},
    );
    final user = r['record'] as Map<String, dynamic>;
    final account = '$url ${user['id']}';
    if (_settings.get('sync.account') != account) {
      // inny serwer lub użytkownik: poprzedni stan synchronizacji nie pasuje
      db.execute('DELETE FROM sync_state');
      db.execute('DELETE FROM photo_uploads');
      _settings.set('sync.cursor', '');
      _settings.set('sync.account', account);
    }
    _settings.set('sync.server', url);
    _settings.set('sync.email', identity.trim());
    _remember(r);
  }

  void _remember(Map<String, dynamic> auth) {
    final record = auth['record'] as Map<String, dynamic>;
    _settings.set('sync.users', record.containsKey('can_prices') ? '1' : '0');
    _settings.set('sync.token', auth['token'] as String);
    _settings.set('sync.role', record['role'] as String? ?? '');
  }

  void logout() => _settings.set('sync.token', '');

  /// [canApply] wstrzymuje zapis do bazy, gdy użytkownik coś właśnie edytuje;
  /// wysyłanie działa wtedy nadal. [confirmDeletes] przepuszcza masowe usunięcia.
  Future<SyncResult?> run({
    bool Function()? canApply,
    bool confirmDeletes = false,
  }) async {
    if (!loggedIn) return null;
    final api = Api(server, _settings.get('sync.token'));
    bool free() => canApply?.call() ?? true;
    try {
      _remember(await api.call('POST', '$_users/auth-refresh'));
      api.token = _settings.get('sync.token');
      final result = SyncResult();
      final remote = await _fetch(api);
      var apply = free();
      // liczone także przy otwartej edycji, żeby ostrzeżenie nie znikało
      if (!confirmDeletes) {
        final deletes = _incomingDeletes(remote);
        if (deletes >= deleteLimit) {
          result.held = deletes;
          apply = false;
        }
      }
      if (!apply && result.held == 0) result.deferred = remote.isNotEmpty;
      if (apply && remote.isNotEmpty) {
        _dailyBackup();
        _apply(remote, result);
      }
      await _push(api, result, () => apply && free(), confirmDeletes);
      final (files, failed) = await syncPhotoFiles(db, directory, api);
      result
        ..files = files
        ..failedFiles = failed;
      return result;
    } on ApiException catch (e) {
      if (e.status == 401) {
        logout();
        throw ApiException(401, 'Sesja wygasła. Zaloguj się ponownie.');
      }
      rethrow;
    }
  }

  /// Czy coś na tym urządzeniu czeka na wysłanie.
  bool hasPending() => kinds.any((kind) {
    final sent = _sent(kind);
    return readDocs(db, kind).entries.any(
      (e) => sent.containsKey(e.key)
          ? !_unchanged(sent, kind, e.key, e.value)
          : !e.value.deleted,
    );
  });

  int _incomingDeletes(List<Map<String, dynamic>> remote) {
    if (remote.isEmpty) return 0;
    final local = {for (final k in kinds) k: readDocs(db, k)};
    return remote.where((r) {
      final doc = local[r['kind']]?[r['rid']];
      return r['kind'] != 'shopping' &&
          r['deleted'] == true &&
          doc != null &&
          !doc.deleted;
    }).length;
  }

  Directory get backups => Directory(p.join(directory, 'kopie'));

  /// Jedna kopia dziennie przed przyjęciem zmian z serwera; zostaje 7.
  void _dailyBackup() {
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final path = p.join(backups.path, 'obwod-$day.db');
    if (File(path).existsSync()) return;
    backupDatabase(db, path);
    final old = backupFiles();
    for (final f in old.skip(7)) {
      f.deleteSync();
    }
  }

  /// Od najnowszej.
  List<File> backupFiles() => !backups.existsSync()
      ? []
      : (backups
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.db'))
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path)));

  /// Zmiany z serwera od ostatniego razu (stronicowanie po dacie i id).
  Future<List<Map<String, dynamic>>> _fetch(Api api) async {
    final all = <Map<String, dynamic>>[];
    var date = _settings.get('sync.cursor'), id = '';
    while (true) {
      final r = await api.call(
        'GET',
        _records,
        query: {
          'perPage': '200',
          'skipTotal': '1',
          'sort': 'updated,id',
          if (date.isNotEmpty)
            'filter':
                '(updated>${_quote(date)} || (updated=${_quote(date)} && id>${_quote(id)}))',
        },
      );
      final items = (r['items'] as List).cast<Map<String, dynamic>>();
      if (items.isEmpty) return all;
      all.addAll(items);
      date = items.last['updated'] as String;
      id = items.last['id'] as String;
    }
  }

  static String _quote(String s) => '"${s.replaceAll('"', '')}"';

  ({int rev, Doc doc, String pbId})? _base(String kind, String rid) {
    final r = db.select('SELECT * FROM sync_state WHERE kind=? AND rid=?', [
      kind,
      rid,
    ]).firstOrNull;
    if (r == null) return null;
    final s = jsonDecode(r['doc'] as String) as Map<String, dynamic>;
    return (
      rev: r['rev'] as int,
      pbId: r['pb_id'] as String,
      doc: Doc(
        s['data'] as Map<String, dynamic>,
        deleted: s['deleted'] as bool,
      ),
    );
  }

  static String _encode(Doc doc) =>
      jsonEncode({'data': doc.data, 'deleted': doc.deleted});

  /// Czy rekord jest taki sam, jak ostatnio na serwerze. Najpierw porównanie
  /// zapisu znak w znak, dopiero potem rozbieranie obu wersji.
  bool _unchanged(Map<String, String> sent, String kind, String rid, Doc doc) {
    final stored = sent[rid];
    if (stored == null) return false;
    if (stored == _encode(doc)) return true;
    return doc.same(_base(kind, rid)?.doc);
  }

  /// Zapisane wersje z serwera dla jednego rodzaju.
  Map<String, String> _sent(String kind) => {
    for (final r in db.select('SELECT rid,doc FROM sync_state WHERE kind=?', [
      kind,
    ]))
      r['rid'] as String: r['doc'] as String,
  };

  void _setBase(String kind, String rid, int rev, String pbId, Doc doc) =>
      db.execute(
        'INSERT OR REPLACE INTO sync_state(kind,rid,rev,pb_id,doc) VALUES(?,?,?,?,?)',
        [kind, rid, rev, pbId, _encode(doc)],
      );

  void _keep(String kind, String rid, Doc doc, String reason) => db.execute(
    'INSERT INTO conflicts(kind,rid,doc,reason,at) VALUES(?,?,?,?,?)',
    [
      kind,
      rid,
      jsonEncode({'data': doc.data, 'deleted': doc.deleted}),
      reason,
      now(),
    ],
  );

  /// Wersja z serwera wygrywa; lokalna, jeśli różna, trafia do konfliktów.
  bool _take(
    Map<String, dynamic> record,
    Doc? local,
    SyncResult result,
    String reason, {
    bool canMerge = true,
  }) {
    final kind = record['kind'] as String, rid = record['rid'] as String;
    final base = _base(kind, rid);
    final doc = Doc(
      record['data'] as Map<String, dynamic>? ?? {},
      deleted: record['deleted'] as bool,
    );
    db.execute('SAVEPOINT take');
    try {
      final changedHere = local != null && !local.same(base?.doc);
      if (!doc.same(local)) {
        final merged = changedHere && canMerge && base != null
            ? mergeDocs(kind, base.doc, local, doc)
            : null;
        if (merged != null) {
          // baza = wersja serwera, więc połączony wynik zostanie wysłany
          writeDoc(db, kind, rid, merged);
          result.merged++;
        } else {
          if (changedHere) {
            _keep(kind, rid, local, reason);
            result.conflicts++;
          }
          writeDoc(db, kind, rid, doc);
        }
        result.received++;
      }
      _setBase(kind, rid, record['rev'] as int, record['id'] as String, doc);
      db.execute('RELEASE take');
      return true;
    } catch (_) {
      // uszkodzony rekord nie może zablokować reszty
      db.execute('ROLLBACK TO take');
      db.execute('RELEASE take');
      result.skipped++;
      return false;
    }
  }

  void _apply(List<Map<String, dynamic>> remote, SyncResult result) {
    if (remote.isEmpty) return;
    final local = {for (final k in kinds) k: readDocs(db, k)};
    db.execute('BEGIN');
    for (final r in remote) {
      final docs = local[r['kind']];
      if (docs == null) continue; // rodzaj z nowszej wersji programu
      final base = _base(r['kind'] as String, r['rid'] as String);
      if (base != null && base.rev >= (r['rev'] as int)) continue;
      _take(r, docs[r['rid']], result, 'zmienione też na innym urządzeniu');
    }
    _settings.set('sync.cursor', remote.last['updated'] as String);
    db.execute('COMMIT');
  }

  Future<void> _push(
    Api api,
    SyncResult result,
    bool Function() mayApply,
    bool confirmDeletes,
  ) async {
    var holdDeletes = false;
    if (!confirmDeletes) {
      var deletes = 0;
      for (final kind in kinds.where((k) => k != 'shopping')) {
        for (final e in readDocs(db, kind).entries) {
          final base = _base(kind, e.key);
          if (e.value.deleted && base != null && !base.doc.deleted) deletes++;
        }
      }
      if (deletes >= deleteLimit) {
        holdDeletes = true;
        result.held += deletes;
      }
    }
    for (final kind in kinds) {
      // oddech dla interfejsu między rodzajami danych
      await Future<void>.delayed(Duration.zero);
      final sent = _sent(kind);
      for (final e in readDocs(db, kind).entries) {
        final doc = e.value;
        if (sent.containsKey(e.key)
            ? _unchanged(sent, kind, e.key, doc)
            : doc.deleted) {
          continue;
        }
        final base = _base(kind, e.key);
        if (holdDeletes && doc.deleted && kind != 'shopping') continue;
        final rev = (base?.rev ?? 0) + 1;
        final body = {'data': doc.data, 'deleted': doc.deleted, 'rev': rev};
        try {
          final r = base == null
              ? await api.call(
                  'POST',
                  _records,
                  body: {...body, 'kind': kind, 'rid': e.key},
                )
              : await api.call('PATCH', '$_records/${base.pbId}', body: body);
          _setBase(kind, e.key, rev, r['id'] as String, doc);
          result.sent++;
        } on ApiException catch (error) {
          if (![400, 403, 404].contains(error.status)) rethrow;
          // przy otwartej edycji nie nadpisujemy bazy: rozstrzygniemy później
          if (mayApply()) await _rejected(api, kind, e.key, result);
        }
      }
    }
  }

  /// Serwer odrzucił zapis: ktoś był szybszy albo rola na to nie pozwala.
  Future<void> _rejected(
    Api api,
    String kind,
    String rid,
    SyncResult result,
  ) async {
    final r = await api.call(
      'GET',
      _records,
      query: {'filter': 'kind=${_quote(kind)} && rid=${_quote(rid)}'},
    );
    final found = (r['items'] as List).cast<Map<String, dynamic>>();
    if (found.isEmpty) {
      result.skipped++; // nowy rekord bez uprawnień zostaje tylko lokalnie
      return;
    }
    final base = _base(kind, rid);
    final newer = base == null || (found.first['rev'] as int) > base.rev;
    _take(
      found.first,
      readDocs(db, kind)[rid],
      result,
      newer ? 'zmienione też na innym urządzeniu' : 'brak uprawnień',
      // przy braku uprawnień połączony wynik znów zostałby odrzucony
      canMerge: newer,
    );
  }

  List<Conflict> conflicts() => [
    for (final r in db.select('SELECT * FROM conflicts ORDER BY id DESC'))
      () {
        final s = jsonDecode(r['doc'] as String) as Map<String, dynamic>;
        return Conflict(
          r['id'] as int,
          r['kind'] as String,
          r['rid'] as String,
          Doc(s['data'] as Map<String, dynamic>, deleted: s['deleted'] as bool),
          r['reason'] as String,
          r['at'] as int,
        );
      }(),
  ];

  /// Przywraca odłożoną wersję; przy następnej synchronizacji pójdzie na serwer.
  void restore(Conflict c) {
    writeDoc(db, c.kind, c.rid, c.doc);
    dismiss(c);
  }

  void dismiss(Conflict c) =>
      db.execute('DELETE FROM conflicts WHERE id=?', [c.id]);
}
