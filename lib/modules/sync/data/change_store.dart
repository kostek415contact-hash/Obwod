import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/change_log.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/table_versions.dart';
import 'package:obwod/modules/sync/data/sync_base.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';

/// Rekord: rodzaj i identyfikator.
typedef Key = (String, String);

/// Zmiany zapisane na tym urządzeniu i ich związek z tabelami programu.
///
/// Wersje tabel, przy których dany rodzaj nie miał nic do zapisania.
final _clean = Expando<Map<String, int>>();

final _inserts = Expando<PreparedStatement>();

/// W „sync_state” leży każdy rekord tak, jak go ostatnio zapisaliśmy jako
/// zmiany. Czym tabela się od tego różni, to nowa zmiana użytkownika.
mixin ChangeStore on SyncBase {
  /// false przed pierwszym połączeniem z serwerem: dopóki nie wiadomo, co on
  /// już ma, lokalnych danych nie zapisujemy jako zmian.
  bool get joined => settings.get('crdt.joined') == '1';

  Map<String, String> _known(String kind) => {
    for (final r in db.select('SELECT rid,doc FROM sync_state WHERE kind=?', [
      kind,
    ]))
      r['rid'] as String: r['doc'] as String,
  };

  void _remember(String kind, String rid, Doc doc) => db.execute(
    'INSERT OR REPLACE INTO sync_state(kind,rid,rev,pb_id,doc) '
    'VALUES(?,?,0,?,?)',
    [kind, rid, '', doc.encoded],
  );

  /// Rekordy zmienione od ostatniego zapisu; usunięte, których serwer nigdy
  /// nie widział, nie liczą się.
  Iterable<(String, String, Doc)> _edited(Iterable<String> only) sync* {
    final clean = _clean[db] ??= {};
    for (final kind in only) {
      final version = kindVersion(db, kind);
      // nic nie ruszyło tych tabel od czasu, gdy nie było w nich zmian
      if (clean[kind] == version) continue;
      final known = _known(kind);
      var edited = false;
      for (final e in readDocs(db, kind).entries) {
        final stored = known[e.key];
        if (stored == e.value.encoded) continue;
        if (stored == null && e.value.deleted) continue;
        edited = true;
        yield (kind, e.key, e.value);
      }
      // w transakcji stan może zostać jeszcze wycofany
      if (!edited && db.autocommit) clean[kind] = version;
    }
  }

  /// Czy coś na tym urządzeniu czeka na wysłanie.
  bool hasPending([Iterable<String> only = kinds]) =>
      db.select('SELECT 1 FROM changes WHERE sent=0 LIMIT 1').isNotEmpty ||
      _edited(only).isNotEmpty;

  ChangeLog _log() => ChangeLog(
    HlcClock(device, last: settings.get('crdt.hlc')),
    author: email,
  );

  List<Change> stored(String kind, String rid) => [
    for (final r in db.select('SELECT * FROM changes WHERE kind=? AND rid=?', [
      kind,
      rid,
    ]))
      Change.fromJson(r),
  ];

  /// Przy pierwszej synchronizacji to setki tysięcy wierszy, więc zapytanie
  /// kompilujemy raz.
  PreparedStatement get _insertion => _inserts[db] ??= db.prepare(
    'INSERT OR IGNORE INTO changes(cid,kind,rid,field,value,hlc,base,device,'
    'author,sent) VALUES(?,?,?,?,?,?,?,?,?,?)',
  );

  void _insert(Change c, {required bool sent}) => _insertion.execute([
    c.cid,
    c.kind,
    c.rid,
    c.field,
    c.value,
    c.hlc,
    c.base,
    c.device,
    c.author,
    sent ? 1 : 0,
  ]);

  void _atomic(void Function() work) {
    db.execute('SAVEPOINT crdt');
    try {
      work();
      db.execute('RELEASE crdt');
    } catch (_) {
      db.execute('ROLLBACK TO crdt');
      db.execute('RELEASE crdt');
      rethrow;
    }
  }

  /// Zapisuje edycje użytkownika jako zmiany i zwraca ich liczbę. Trzeba to robić od razu po
  /// edycji, także bez sieci, bo znacznik czasu mówi, która zmiana jest
  /// nowsza.
  int capture([Iterable<String> only = kinds]) {
    if (!joined) return 0;
    final edited = _edited(only).toList();
    if (edited.isEmpty) return 0;
    final log = _log();
    var made = 0;
    _atomic(() {
      for (final (kind, rid, doc) in edited) {
        log.add(stored(kind, rid));
        for (final c in log.record(kind, rid, doc)) {
          _insert(c, sent: false);
          made++;
        }
        _remember(kind, rid, doc);
      }
      settings.set('crdt.hlc', log.clock.last);
    });
    return made;
  }

  /// Przyjmuje zmiany z serwera: dopisuje je i składa rekordy od nowa.
  /// Wywołujący robi przed tym [capture], bez przerwy na nic innego.
  /// [sent] to rekordy wysłane przed chwilą z tego urządzenia.
  void merge(List<Change> incoming, SyncResult result, Set<Key> sent) {
    final first = !joined;
    final log = _log();
    final local = {for (final k in kinds) k: readDocs(db, k)};
    final fresh = <Key, List<Change>>{};
    _atomic(() {
      for (final c in incoming) {
        if (local[c.kind] == null) continue; // rodzaj z nowszej wersji
        final had = db.select('SELECT 1 FROM changes WHERE cid=?', [c.cid]);
        if (had.isNotEmpty) {
          db.execute('UPDATE changes SET sent=1 WHERE cid=?', [c.cid]);
        } else {
          (fresh[(c.kind, c.rid)] ??= []).add(c);
        }
      }
      final written = <Key>[];
      for (final e in fresh.entries) {
        final (kind, rid) = e.key;
        log.add(stored(kind, rid));
        log.add(e.value);
        final before = local[kind]![rid];
        // zmiany zostają zawsze: duży rekord przychodzi w kawałkach i może
        // dać się złożyć dopiero po następnym pobraniu
        for (final c in e.value) {
          _insert(c, sent: true);
        }
        try {
          final doc = log.doc(kind, rid)!;
          final changed = !doc.same(before) && !(doc.deleted && before == null);
          _atomic(() {
            if (!changed) return;
            // pierwsze połączenie: serwer ma inaczej, moja wersja zostaje
            // do przywrócenia
            if (first && before != null && !_has(kind, rid)) {
              _keep(kind, rid, before, 'inna wersja na serwerze');
              result.conflicts++;
            }
            writeDoc(db, kind, rid, doc);
          });
          written.add(e.key);
          if (changed) {
            result.received++;
            if (sent.contains(e.key)) result.merged++;
          }
        } catch (_) {
          // uszkodzony rekord nie może zablokować reszty
          result.skipped++;
        }
      }
      _rememberAll(written);
      _review(log, written, result);
      settings.set('crdt.hlc', log.clock.last);
    });
  }

  bool _has(String kind, String rid) => db.select(
    'SELECT 1 FROM sync_state WHERE kind=? AND rid=?',
    [kind, rid],
  ).isNotEmpty;

  /// Po zapisie pamiętamy rekordy w tej postaci, w jakiej leżą w tabelach.
  /// Każdy rodzaj czytany raz, nie po każdym rekordzie.
  void _rememberAll(Iterable<Key> records) {
    final read = <String, Map<String, Doc>>{};
    for (final (kind, rid) in records) {
      final doc = (read[kind] ??= readDocs(db, kind))[rid];
      if (doc != null) _remember(kind, rid, doc);
    }
  }

  /// Serwer nie przyjął zmian: wraca to, co na nim jest, a moja wersja
  /// czeka w odłożonych. Zwraca nowe rekordy, których serwer w ogóle nie ma:
  /// zostają tylko tutaj i po [forget] spróbujemy je wysłać jeszcze raz.
  List<Key> reject(List<Change> rejected, SyncResult result) {
    final records = <Key>{for (final c in rejected) (c.kind, c.rid)};
    final log = _log();
    final unknown = <Key>[];
    _atomic(() {
      final before = {
        for (final (kind, rid) in records) (kind, rid): readDocs(db, kind)[rid],
      };
      for (final c in rejected) {
        db.execute('DELETE FROM changes WHERE cid=?', [c.cid]);
      }
      final written = <Key>[];
      for (final (kind, rid) in records) {
        final mine = before[(kind, rid)];
        final rest = stored(kind, rid);
        if (rest.isEmpty) {
          unknown.add((kind, rid));
          result.skipped++;
          continue;
        }
        log.add(rest);
        final doc = log.doc(kind, rid)!;
        if (mine != null && !doc.same(mine)) {
          _keep(kind, rid, mine, 'brak uprawnień');
          result.conflicts++;
        }
        writeDoc(db, kind, rid, doc);
        written.add((kind, rid));
      }
      _rememberAll(written);
    });
    return unknown;
  }

  void forget(Iterable<Key> records) {
    for (final (kind, rid) in records) {
      db.execute('DELETE FROM sync_state WHERE kind=? AND rid=?', [kind, rid]);
    }
  }

  void _keep(String kind, String rid, Doc doc, String reason) => db.execute(
    'INSERT INTO conflicts(kind,rid,doc,reason,at) VALUES(?,?,?,?,?)',
    [kind, rid, doc.encoded, reason, now()],
  );

  /// Lista „sprawdź” dla podanych rekordów: dochodzą nowe kolizje, a znikają
  /// rozstrzygnięte (także na innym urządzeniu).
  void _review(ChangeLog log, Iterable<Key> records, SyncResult result) {
    for (final (kind, rid) in records) {
      final found = {
        for (final c in log.collisions([(kind, rid)])) c.field: c,
      };
      final listed = {
        for (final r in db.select(
          "SELECT id,field,value,other FROM conflicts "
          "WHERE kind=? AND rid=? AND field<>''",
          [kind, rid],
        ))
          r['field'] as String: r,
      };
      for (final e in listed.entries) {
        final c = found[e.key];
        if (c == null ||
            c.value != e.value['value'] ||
            c.others.first.value != e.value['other']) {
          db.execute('DELETE FROM conflicts WHERE id=?', [e.value['id']]);
        }
      }
      for (final c in found.values) {
        final old = listed[c.field];
        if (old != null &&
            c.value == old['value'] &&
            c.others.first.value == old['other']) {
          continue;
        }
        final doc = log.doc(kind, rid)!;
        db.execute(
          'INSERT INTO conflicts(kind,rid,doc,reason,at,field,value,other) '
          'VALUES(?,?,?,?,?,?,?,?)',
          [
            kind,
            rid,
            doc.encoded,
            'zmienione na dwóch urządzeniach',
            now(),
            c.field,
            c.value,
            c.others.first.value,
          ],
        );
        result.conflicts++;
      }
    }
  }

  /// Decyzja o polu „sprawdź”: [value] obowiązuje na wszystkich urządzeniach.
  void settle(String kind, String rid, String field, String value) {
    capture([kind]);
    final log = _log()..add(stored(kind, rid));
    final found = log.collisions([(kind, rid)]).where((c) => c.field == field);
    if (found.isEmpty) return;
    _atomic(() {
      _insert(log.resolve(found.first, value), sent: false);
      writeDoc(db, kind, rid, log.doc(kind, rid)!);
      _rememberAll([(kind, rid)]);
      _review(log, [(kind, rid)], SyncResult());
      settings.set('crdt.hlc', log.clock.last);
    });
  }

  /// Obie strony pola „sprawdź”: ta, która obowiązuje, i ta druga.
  (Change, Change)? sides(String kind, String rid, String field) {
    final all = stored(kind, rid);
    final log = _log()..add(all);
    final found = log.collisions([(kind, rid)]).where((c) => c.field == field);
    if (found.isEmpty) return null;
    final winners = [
      for (final c in all)
        if (c.field == field && c.value == found.first.value) c,
    ]..sort((a, b) => b.hlc.compareTo(a.hlc));
    if (winners.isEmpty) return null;
    return (winners.first, found.first.others.first);
  }

  /// Ostatnie zmiany, od najnowszej.
  List<Change> recentChanges([int limit = 2000]) => [
    for (final r in db.select(
      'SELECT * FROM changes ORDER BY hlc DESC LIMIT ?',
      [limit],
    ))
      Change.fromJson(r),
  ];

  int get waitingCount =>
      db.select('SELECT COUNT(*) FROM changes WHERE sent=0').first.values.first
          as int;

  /// Ostrzeżenie o źle ustawionym zegarze albo null. „crdt.skew” to różnica
  /// względem serwera zmierzona przy ostatnim połączeniu.
  String? clockWarning() {
    final skew = int.tryParse(settings.get('crdt.skew')) ?? 0;
    final clock = HlcClock(device, last: settings.get('crdt.hlc'));
    return clock.warning(
      serverTime: skew == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(now() - skew),
    );
  }
}
