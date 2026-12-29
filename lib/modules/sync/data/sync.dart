import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/users/data/devices.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/photos/data/network.dart';
import 'package:obwod/modules/photos/data/photo_sync.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/change_api.dart';
import 'package:obwod/modules/sync/data/change_store.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/fields.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/sync_auth.dart';
import 'package:obwod/modules/sync/data/sync_base.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';
import 'package:obwod/modules/sync/data/sync_state.dart';

export 'package:obwod/modules/sync/data/sync_result.dart';

/// Tyle usunięć naraz wymaga potwierdzenia.
const deleteLimit = 10;

/// Logowanie i synchronizacja. Stan trzymany w bazie programu.
class Sync extends SyncBase with SyncAuth, ChangeStore, SyncState {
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
        final auth = await api.call('POST', '$usersPath/auth-refresh');
        remember(auth);
      } on ApiException catch (e) {
        if (e.status != 403) rethrow;
        logout();
        throw ApiException(403, 'Konto zostało zablokowane.');
      }
      api.token = token;
      // drobne różnice to zaokrąglenia i czas przesyłania
      final skew = api.skew ?? 0;
      final off = skew.abs() > clockTolerance.inMilliseconds;
      settings.set('crdt.skew', off ? '$skew' : '');
      await _report(api);
      if (await _wentBack(api)) resend();
      final result = SyncResult();
      final sent = <Key>{};
      final refused = <Key>{};
      Future<void> send() =>
          _send(api, result, free, confirmDeletes, sent, refused);
      // edycje sprzed tej chwili dostają znacznik czasu od razu
      capture();
      // bez wiedzy, co ma serwer, najpierw pobieramy
      if (joined && settings.get('sync.cursor').isNotEmpty) {
        await send();
      }
      Future<void> receive() =>
          _receive(api, result, free, confirmDeletes, sent);
      await receive();
      if (free() && _jobsChanged()) {
        // nowe zlecenie odsłania klienta, którego zmiany są starsze niż
        // ostatnie pobranie, więc bierzemy wszystko od nowa
        settings.set('sync.cursor', '');
        await receive();
      }
      await send();
      forget(refused);
      result.sent = sent.length;
      // na danych komórkowych pliki mogą poczekać; opisy zdjęć idą od razu
      final wait =
          settings.get('photos.wifiOnly') == '1' && await onMeteredNetwork();
      final (files, failed) = wait
          ? (0, 0)
          : await syncPhotoFiles(db, directory, api);
      result
        ..files = files
        ..failedFiles = failed;
      return result;
    } on ApiException catch (e) {
      if (e.status == 401) {
        logout();
        throw ApiException(401, 'Sesja wygasła. Zaloguj się ponownie.');
      }
      if (e.status == 404) {
        throw ApiException(
          404,
          'Serwer nie ma jeszcze tej aktualizacji (pobiera ją sam w ciągu '
          'kilku minut).',
        );
      }
      rethrow;
    }
  }

  Future<void> _receive(
    Api api,
    SyncResult result,
    bool Function() free,
    bool confirmDeletes,
    Set<Key> sent,
  ) async {
    final after = int.tryParse(settings.get('sync.cursor')) ?? 0;
    final got = await ChangeApi(api).pull(after);
    if (!confirmDeletes) {
      // liczone także przy otwartej edycji, żeby ostrzeżenie nie znikało
      final deletes = _incomingDeletes(got.changes);
      if (deletes >= deleteLimit) {
        result.held = deletes;
        return;
      }
    }
    if (!free()) {
      result.deferred = got.changes.any((c) => c.device != device);
      return;
    }
    // kopia sprzed przełączenia na zmiany pól, na wszelki wypadek
    if (!joined) {
      final before = p.join(directory, 'przed-przelaczeniem.db');
      if (!File(before).existsSync()) backupDatabase(db, before);
    }
    // od tego miejsca bez przerw: nic nie może wejść między zapis a scalanie
    capture();
    if (got.changes.isNotEmpty) {
      if (got.changes.any((c) => c.device != device)) _dailyBackup();
      merge(got.changes, result, sent);
      _noteCreated(got.changes);
    }
    settings.set('crdt.joined', '1');
    settings.set('sync.cursor', '${got.cursor}');
    if (got.changes.isNotEmpty) {
      settings.set('sync.cursorCid', got.changes.last.cid);
    }
    capture();
  }

  /// Migawka przywraca serwer bez żadnego znaku. Poznajemy to po tym, że
  /// ostatniej pobranej zmiany nie ma już pod jej numerem.
  Future<bool> _wentBack(Api api) async {
    final cursor = int.tryParse(settings.get('sync.cursor'));
    final cid = settings.get('sync.cursorCid');
    if (cursor == null || cid.isEmpty) return false;
    return await ChangeApi(api).position(cid) != cursor;
  }

  Future<void> _send(
    Api api,
    SyncResult result,
    bool Function() free,
    bool confirmDeletes,
    Set<Key> sent,
    Set<Key> refused,
  ) async {
    if (!joined) return;
    var waiting = [
      for (final r in db.select(
        'SELECT * FROM changes WHERE sent=0 ORDER BY hlc',
      ))
        Change.fromJson(r),
    ];
    if (waiting.isEmpty) return;
    if (!confirmDeletes) {
      final removed = {
        for (final c in waiting)
          if (_removes(c) && c.kind != 'shopping') (c.kind, c.rid),
      };
      if (removed.length >= deleteLimit) {
        result.held = removed.length;
        waiting = [
          for (final c in waiting)
            if (!removed.contains((c.kind, c.rid))) c,
        ];
      }
    }
    // odmówione w tym przebiegu nie idą drugi raz
    waiting = [
      for (final c in waiting)
        if (!refused.contains((c.kind, c.rid))) c,
    ];
    final rejected = await ChangeApi(api).push(waiting);
    final no = {for (final c in rejected) c.cid};
    db.execute('BEGIN');
    for (final c in waiting) {
      if (no.contains(c.cid)) continue;
      db.execute('UPDATE changes SET sent=1 WHERE cid=?', [c.cid]);
      sent.add((c.kind, c.rid));
    }
    db.execute('COMMIT');
    // przy otwartej edycji nie nadpisujemy bazy: rozstrzygniemy później
    if (rejected.isNotEmpty && free()) {
      capture();
      refused.addAll(reject(rejected, result));
    }
  }

  static bool _removes(Change c) =>
      c.value == 'true' && c.field == path([deletedMark]);

  int _incomingDeletes(List<Change> incoming) {
    if (incoming.isEmpty) return 0;
    final local = {for (final k in kinds) k: readDocs(db, k)};
    return {
      for (final c in incoming)
        if (_removes(c) &&
            c.device != device &&
            c.kind != 'shopping' &&
            local[c.kind]?[c.rid]?.deleted == false)
          (c.kind, c.rid),
    }.length;
  }

  /// Klienci założeni przez tę osobę na innym urządzeniu też są „jej”.
  void _noteCreated(List<Change> incoming) {
    if (!access.onlyMine) return;
    final more = {
      ...settings.get('mine.clients').split(','),
      for (final c in incoming)
        if (c.kind == 'client' &&
            c.author == email &&
            c.field == path([deletedMark]))
          c.rid,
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
}
