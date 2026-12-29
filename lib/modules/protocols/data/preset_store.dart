import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';

/// Zapis tabeli `presets`: zestawy punktów i mierniki.
/// Ta sama nazwa daje na każdym urządzeniu ten sam rekord.
String presetId(String type, String name) =>
    sha256.convert(utf8.encode('$type:$name')).toString().substring(0, 32);

void putPreset(Database db, String type, String name, Object value) =>
    db.execute(
      'INSERT OR REPLACE INTO presets(id,type,name,value,updated_at,deleted) '
      'VALUES(?,?,?,?,?,0)',
      [presetId(type, name), type, name, jsonEncode(value), now()],
    );

void removePreset(Database db, String type, String name) => db.execute(
  'UPDATE presets SET deleted=1, updated_at=? WHERE id=?',
  [now(), presetId(type, name)],
);

Iterable<(String, Object?)> listPresets(Database db, String type) sync* {
  for (final r in db.select(
    'SELECT name,value FROM presets WHERE type=? AND deleted=0 ORDER BY name',
    [type],
  )) {
    try {
      yield (r['name'] as String, jsonDecode(r['value'] as String));
    } on FormatException {
      continue;
    }
  }
}

/// Wersje do 0.51 trzymały zestawy w ustawieniach: przenosi je do tabeli.
void importPresets(Database db) {
  for (final (key, type) in [
    ('proto.sets', 'set'),
    ('proto.meters', 'meter'),
  ]) {
    final old = db.select('SELECT value FROM settings WHERE key=?', [key]);
    if (old.isEmpty) continue;
    try {
      final v = jsonDecode(old.first['value'] as String) as Map;
      for (final e in v.entries) {
        putPreset(db, type, e.key as String, e.value as Object);
      }
    } on Object {
      // uszkodzony zapis pomijamy
    }
    db.execute('DELETE FROM settings WHERE key=?', [key]);
  }
}
