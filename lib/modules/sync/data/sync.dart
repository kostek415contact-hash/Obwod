import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/users/data/devices.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/photos/data/photo_sync.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/sync_auth.dart';
import 'package:obwod/modules/sync/data/sync_base.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';
import 'package:obwod/modules/sync/data/sync_state.dart';

export 'package:obwod/modules/sync/data/sync_result.dart';

/// Tyle usunięć naraz wymaga potwierdzenia.
const deleteLimit = 10;

/// Logowanie i synchronizacja. Stan trzymany w bazie programu.
class Sync extends SyncBase with SyncAuth, SyncState {
  Sync(super.db, super.directory, [super.secrets]);

  /// Nazwa tego urządzenia na liście w programie.
  static String deviceName = 'komputer';

  DateTime? _reported;

  /// Najwyżej raz na godzinę dopisuje to urządzenie do listy na serwerze.
  Future<void> _report(Api api) async {
    final now = DateTime.now();
    final last = _reported;
    if (last != null && now.difference(last) < const Duration(hours: 1)) {
      return;
    }
    try {
      await DeviceRepo(api).report(
        user: userId,
        device: device,
        name: deviceName,
        version: appVersion,
      );
      _reported = now;
    } on ApiException catch (e) {
      // serwer bez listy urządzeń albo starsze zasady: synchronizacja idzie dalej
      if (e.status == 401) rethrow;
      _reported = now;
    }
  }

  /// [canApply] wstrzymuje zapis do bazy, gdy użytkownik coś właśnie edytuje;
  /// wysyłanie działa wtedy nadal. [confirmDeletes] przepuszcza masowe usunięcia.
  Future<SyncResult?> run({
    bool Function()? canApply,
    bool confirmDeletes = false,
  }) async {
    if (!loggedIn) return null;
    final api = Api(server, token);
    bool free() => canApply?.call() ?? true;
    try {
      try {
        remember(await api.call('POST', '$usersPath/auth-refresh'));
      } on ApiException catch (e) {
        if (e.status != 403) rethrow;
        logout();
        throw ApiException(403, 'Konto zostało zablokowane.');
      }
      api.token = token;
      await _report(api);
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
        applyRemote(remote, result);
        _noteCreated(remote);
      }
      if (apply && _jobsChanged()) {
        // nowe zlecenie odsłania klienta, którego rekordy są starsze niż
        // ostatnie pobranie, więc bierzemy wszystko od nowa
        settings.set('sync.cursor', '');
        final again = await _fetch(api);
        if (free() && again.isNotEmpty) {
          applyRemote(again, result);
          _noteCreated(again);
        }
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

  /// Klienci założeni przez tę osobę na innym urządzeniu też są „jej”.
  void _noteCreated(List<Map<String, dynamic>> remote) {
    if (!access.onlyMine) return;
    final known = {...settings.get('mine.clients').split(',')};
    final more = {
      ...known,
      for (final r in remote)
        if (r['kind'] == 'client' && r['creator'] == email) r['rid'] as String,
    }..remove('');
    settings.set('mine.clients', more.join(','));
  }

  bool _jobsChanged() {
    if (!access.onlyMine) return false;
    final now = [
      for (final r in db.select(
        'SELECT DISTINCT client_id FROM jobs '
        'WHERE deleted=0 AND worker=? AND client_id IS NOT NULL '
        'ORDER BY client_id',
        [email],
      ))
        r['client_id'] as String,
    ].join(',');
    if (now == settings.get('mine.jobs')) return false;
    settings.set('mine.jobs', now);
    return true;
  }

  /// Czy coś na tym urządzeniu czeka na wysłanie.
  bool hasPending([Iterable<String> only = kinds]) => only.any((kind) {
    final sent = sentDocs(kind);
    return readDocs(db, kind).entries.any(
      (e) => sent.containsKey(e.key)
          ? !unchanged(sent, kind, e.key, e.value)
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
    var date = settings.get('sync.cursor'), id = '';
    while (true) {
      final r = await api.call(
        'GET',
        recordsPath,
        query: {
          'perPage': '200',
          'skipTotal': '1',
          'sort': 'updated,id',
          if (date.isNotEmpty)
            'filter':
                '(updated>${quoted(date)} || (updated=${quoted(date)} && id>${quoted(id)}))',
        },
      );
      final items = (r['items'] as List).cast<Map<String, dynamic>>();
      if (items.isEmpty) return all;
      all.addAll(items);
      date = items.last['updated'] as String;
      id = items.last['id'] as String;
    }
  }

  static String quoted(String s) => '"${s.replaceAll('"', '')}"';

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
          final base = baseOf(kind, e.key);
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
      final sent = sentDocs(kind);
      for (final e in readDocs(db, kind).entries) {
        final doc = e.value;
        if (sent.containsKey(e.key)
            ? unchanged(sent, kind, e.key, doc)
            : doc.deleted) {
          continue;
        }
        final base = baseOf(kind, e.key);
        if (holdDeletes && doc.deleted && kind != 'shopping') continue;
        final rev = (base?.rev ?? 0) + 1;
        final body = {'data': doc.data, 'deleted': doc.deleted, 'rev': rev};
        try {
          final r = base == null
              ? await api.call(
                  'POST',
                  recordsPath,
                  body: {...body, 'kind': kind, 'rid': e.key, 'creator': email},
                )
              : await api.call(
                  'PATCH',
                  '$recordsPath/${base.pbId}',
                  body: body,
                );
          setBase(kind, e.key, rev, r['id'] as String, doc);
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
      recordsPath,
      query: {'filter': 'kind=${quoted(kind)} && rid=${quoted(rid)}'},
    );
    final found = (r['items'] as List).cast<Map<String, dynamic>>();
    if (found.isEmpty) {
      result.skipped++; // nowy rekord bez uprawnień zostaje tylko lokalnie
      return;
    }
    final base = baseOf(kind, rid);
    final newer = base == null || (found.first['rev'] as int) > base.rev;
    take(
      found.first,
      readDocs(db, kind)[rid],
      result,
      newer ? 'zmienione też na innym urządzeniu' : 'brak uprawnień',
      // przy braku uprawnień połączony wynik znów zostałby odrzucony
      canMerge: newer,
    );
  }
}
