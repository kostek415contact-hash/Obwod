import 'dart:convert';

import 'package:obwod/core/app.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Własne zestawy punktów i dodatkowe mierniki. Są w ustawieniach, więc
/// zostają na tym urządzeniu.
Map<String, dynamic> _read(AppData app, String key) {
  try {
    final v = jsonDecode(app.settings.get(key));
    return v is Map<String, dynamic> ? v : {};
  } on FormatException {
    return {};
  }
}

/// Zestawy po nazwie, jako protokoły z samymi punktami.
Map<String, Protocol> pointSets(AppData app) => {
  for (final e in _read(app, 'proto.sets').entries)
    e.key: Protocol(
      circuits: [
        for (final j in e.value as List)
          Circuit.fromJson(j as Map<String, dynamic>),
      ],
    ),
};

/// Zapisuje punkty bez odczytów; ta sama nazwa nadpisuje zestaw.
void savePointSet(AppData app, String name, Protocol from) {
  final blank = Protocol(network: from.network);
  final places = {for (final c in from.circuits) placeName(c.level, c.room)};
  app.settings.set(
    'proto.sets',
    jsonEncode({
      ..._read(app, 'proto.sets'),
      name: [for (final c in copyPoints(from, blank, places)) c.toJson()],
    }),
  );
}

void removePointSet(AppData app, String name) => app.settings.set(
  'proto.sets',
  jsonEncode(_read(app, 'proto.sets')..remove(name)),
);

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
    for (final e in _read(app, 'proto.meters').entries)
      if (e.value case [final String name, final String calibration])
        (name: name, serial: e.key, calibration: calibration),
  ];
}

/// Dodatkowe mierniki rozróżnia numer seryjny.
void saveMeter(AppData app, Meter m) => app.settings.set(
  'proto.meters',
  jsonEncode({
    ..._read(app, 'proto.meters'),
    m.serial: [m.name, m.calibration],
  }),
);

void removeMeter(AppData app, String serial) => app.settings.set(
  'proto.meters',
  jsonEncode(_read(app, 'proto.meters')..remove(serial)),
);

void useMeter(Protocol p, Meter m) {
  p.meter = m.name;
  p.extra['meterSerial'] = m.serial;
  p.extra['meterCalibration'] = m.calibration;
}
