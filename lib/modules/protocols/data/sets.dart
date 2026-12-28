import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Własne zestawy punktów i dodatkowe mierniki (tabela `presets`).
/// Synchronizują się między urządzeniami.

/// Ta sama nazwa daje na każdym urządzeniu ten sam rekord.
String presetId(String type, String name) =>
    sha256.convert(utf8.encode('$type:$name')).toString().substring(0, 32);

void _put(Database db, String type, String name, Object value) => db.execute(
  'INSERT OR REPLACE INTO presets(id,type,name,value,updated_at,deleted) '
  'VALUES(?,?,?,?,?,0)',
  [presetId(type, name), type, name, jsonEncode(value), now()],
);

void _remove(Database db, String type, String name) => db.execute(
  'UPDATE presets SET deleted=1, updated_at=? WHERE id=?',
  [now(), presetId(type, name)],
);

Iterable<(String, Object?)> _list(Database db, String type) sync* {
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
        _put(db, type, e.key as String, e.value as Object);
      }
    } on Object {
      // uszkodzony zapis pomijamy
    }
    db.execute('DELETE FROM settings WHERE key=?', [key]);
  }
}

/// Zestawy po nazwie, jako protokoły z samymi punktami.
Map<String, Protocol> pointSets(AppData app) => {
  for (final (name, value) in _list(app.db, 'set'))
    name: Protocol(
      circuits: [
        for (final j in value as List)
          Circuit.fromJson(j as Map<String, dynamic>),
      ],
    ),
};

/// Zapisuje punkty bez odczytów; ta sama nazwa nadpisuje zestaw.
void savePointSet(AppData app, String name, Protocol from) {
  final blank = Protocol(network: from.network);
  final places = {for (final c in from.circuits) placeName(c.level, c.room)};
  _put(app.db, 'set', name, [
    for (final c in copyPoints(from, blank, places)) c.toJson(),
  ]);
}

void removePointSet(AppData app, String name) => _remove(app.db, 'set', name);

typedef Meter = ({String name, String serial, String calibration});

/// Domyślny miernik (z „Danych do protokołów”) i pozostałe.
List<Meter> meters(AppData app) {
  String s(String key) => app.settings.get('proto.$key');
  return [
    if (s('meter').isNotEmpty || s('meterSerial').isNotEmpty)
      (
        name: s('meter'),
        serial: s('meterSerial'),
        calibration: s('meterCalibration'),
      ),
    for (final (serial, value) in _list(app.db, 'meter'))
      if (value case [final String name, final String calibration])
        (name: name, serial: serial, calibration: calibration),
  ];
}

/// Dodatkowe mierniki rozróżnia numer seryjny.
void saveMeter(AppData app, Meter m) =>
    _put(app.db, 'meter', m.serial, [m.name, m.calibration]);

void removeMeter(AppData app, String serial) =>
    _remove(app.db, 'meter', serial);

void useMeter(Protocol p, Meter m) {
  p.meter = m.name;
  p.extra['meterSerial'] = m.serial;
  p.extra['meterCalibration'] = m.calibration;
}
