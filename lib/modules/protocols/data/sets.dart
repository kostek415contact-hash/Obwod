import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/preset_store.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Własne zestawy punktów i dodatkowe mierniki (tabela `presets`).
/// Synchronizują się między urządzeniami.

/// Zestawy po nazwie, jako protokoły z samymi punktami.
Map<String, Protocol> pointSets(AppData app) => {
  for (final (name, value) in listPresets(app.db, 'set'))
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
  putPreset(app.db, 'set', name, [
    for (final c in copyPoints(from, blank, places)) c.toJson(),
  ]);
}

void removePointSet(AppData app, String name) =>
    removePreset(app.db, 'set', name);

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
    for (final (serial, value) in listPresets(app.db, 'meter'))
      if (value case [final String name, final String calibration])
        (name: name, serial: serial, calibration: calibration),
  ];
}

/// Dodatkowe mierniki rozróżnia numer seryjny.
void saveMeter(AppData app, Meter m) =>
    putPreset(app.db, 'meter', m.serial, [m.name, m.calibration]);

void removeMeter(AppData app, String serial) =>
    removePreset(app.db, 'meter', serial);

/// Nazwa skanu dodatkowego miernika; domyślny ma skan bez dopisku.
String meterScanId(String serial) => presetId('meter', serial).substring(0, 8);

void useMeter(Protocol p, Meter m) {
  p.meter = m.name;
  p.extra['meterSerial'] = m.serial;
  p.extra['meterCalibration'] = m.calibration;
}

typedef Person = ({String name, String cert, String valid});

/// Role w protokole: wykonujący pomiary (E) i sprawdzający (D).
const roleLetters = {'inspector': 'E', 'supervisor': 'D'};

/// Główna osoba z „Danych do protokołów”, a po niej pozostałe.
List<Person> people(AppData app, String role) {
  String s(String key) => app.settings.get('proto.$role$key');
  return [
    if (s('').isNotEmpty) (name: s(''), cert: s('Cert'), valid: s('Valid')),
    ...otherPeople(app, role),
  ];
}

List<Person> otherPeople(AppData app, String role) => [
  for (final (_, value) in listPresets(app.db, 'person'))
    if (value
        case [
          final String of,
          final String name,
          final String cert,
          final String valid,
        ]
        when of == role)
      (name: name, cert: cert, valid: valid),
];

void savePerson(AppData app, String role, Person person) => putPreset(
  app.db,
  'person',
  '$role:${person.name}',
  [role, person.name, person.cert, person.valid],
);

void removePerson(AppData app, String role, String name) =>
    removePreset(app.db, 'person', '$role:$name');

/// Nazwa skanu dodatkowej osoby; główna osoba ma skan bez dopisku.
String personScan(String role, String name) =>
    presetId('person', '$role:$name').substring(0, 8);

void usePerson(Protocol p, String role, Person person) {
  role == 'inspector' ? p.inspector = person.name : p.supervisor = person.name;
  p.extra['${role}Cert'] = person.cert;
  p.extra['${role}Valid'] = person.valid;
}

/// Czy w protokole wybrano inną osobę niż główna albo inny miernik.
bool isOwnChoice(AppData app, Protocol p, String key) {
  for (final role in roleLetters.keys) {
    if (key.startsWith(role)) {
      final name = role == 'inspector' ? p.inspector : p.supervisor;
      return name != app.settings.get('proto.$role') &&
          otherPeople(app, role).any((o) => o.name == name);
    }
  }
  if (!key.startsWith('meter')) return false;
  final serial = p.text('meterSerial');
  return serial != app.settings.get('proto.meterSerial') &&
      meters(app).any((m) => m.serial == serial);
}
