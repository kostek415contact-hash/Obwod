import 'dart:convert';

import 'package:obwod/modules/sync/data/change_store.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';

/// Lista rzeczy odłożonych: pola do sprawdzenia i całe wersje z tego
/// urządzenia, których serwer nie przyjął.
mixin SyncState on ChangeStore {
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
          field: r['field'] as String,
          value: r['value'] as String,
          other: r['other'] as String,
        );
      }(),
  ];

  /// Przywraca drugą wartość pola albo odłożoną wersję; przy następnej
  /// synchronizacji pójdzie na serwer.
  void restore(Conflict c) {
    if (c.field.isEmpty) {
      writeDoc(db, c.kind, c.rid, c.doc);
    } else {
      // przy usunięciu drugą stroną jest to, co pod nim dopisano
      settle(c.kind, c.rid, c.field, c.field == '[0]' ? 'false' : c.other);
    }
    _forget(c);
  }

  /// „Jest dobrze”: zostaje to, co obowiązuje.
  void dismiss(Conflict c) {
    if (c.field.isNotEmpty) settle(c.kind, c.rid, c.field, c.value);
    _forget(c);
  }

  void _forget(Conflict c) =>
      db.execute('DELETE FROM conflicts WHERE id=?', [c.id]);
}
