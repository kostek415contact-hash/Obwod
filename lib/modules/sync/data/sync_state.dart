import 'dart:convert';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/merge.dart';
import 'package:obwod/modules/sync/data/sync_base.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';

/// Ostatnie wersje z serwera, przyjmowanie zmian i konflikty.
mixin SyncState on SyncBase {
  ({int rev, Doc doc, String pbId})? baseOf(String kind, String rid) {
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

  static String encodeDoc(Doc doc) => doc.encoded;

  /// Czy rekord jest taki sam, jak ostatnio na serwerze. Najpierw porównanie
  /// zapisu znak w znak, dopiero potem rozbieranie obu wersji.
  bool unchanged(Map<String, String> sent, String kind, String rid, Doc doc) {
    final stored = sent[rid];
    if (stored == null) return false;
    if (stored == encodeDoc(doc)) return true;
    return doc.same(baseOf(kind, rid)?.doc);
  }

  /// Zapisane wersje z serwera dla jednego rodzaju.
  Map<String, String> sentDocs(String kind) => {
    for (final r in db.select('SELECT rid,doc FROM sync_state WHERE kind=?', [
      kind,
    ]))
      r['rid'] as String: r['doc'] as String,
  };

  void setBase(String kind, String rid, int rev, String pbId, Doc doc) =>
      db.execute(
        'INSERT OR REPLACE INTO sync_state(kind,rid,rev,pb_id,doc) VALUES(?,?,?,?,?)',
        [kind, rid, rev, pbId, encodeDoc(doc)],
      );

  void keep(String kind, String rid, Doc doc, String reason) => db.execute(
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
  bool take(
    Map<String, dynamic> record,
    Doc? local,
    SyncResult result,
    String reason, {
    bool canMerge = true,
  }) {
    final kind = record['kind'] as String, rid = record['rid'] as String;
    final base = baseOf(kind, rid);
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
            keep(kind, rid, local, reason);
            result.conflicts++;
          }
          writeDoc(db, kind, rid, doc);
        }
        result.received++;
      }
      setBase(kind, rid, record['rev'] as int, record['id'] as String, doc);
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

  void applyRemote(List<Map<String, dynamic>> remote, SyncResult result) {
    if (remote.isEmpty) return;
    final local = {for (final k in kinds) k: readDocs(db, k)};
    final reason = settings.get('sync.restored') == '1'
        ? 'serwer przywrócono z kopii'
        : 'zmienione też na innym urządzeniu';
    db.execute('BEGIN');
    for (final r in remote) {
      final docs = local[r['kind']];
      if (docs == null) continue; // rodzaj z nowszej wersji programu
      final base = baseOf(r['kind'] as String, r['rid'] as String);
      if (base != null && base.rev >= (r['rev'] as int)) continue;
      take(r, docs[r['rid']], result, reason);
    }
    settings.set('sync.cursor', remote.last['updated'] as String);
    settings.set('sync.restored', '');
    db.execute('COMMIT');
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
