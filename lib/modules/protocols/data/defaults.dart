import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Stałe dane z ekranu „Dane do protokołów”: klucz ustawienia to „proto.<klucz>”.
/// Pusta wartość w ustawieniach oznacza „jak w ostatnim protokole”, dopóki
/// ekran nie został raz otwarty.
const _keys = [
  'inspector',
  'inspectorCert',
  'inspectorValid',
  'supervisor',
  'supervisorCert',
  'supervisorValid',
  'meter',
  'meterSerial',
  'meterCalibration',
  'norms',
];

String _valueOf(Protocol p, String key) => switch (key) {
  'inspector' => p.inspector,
  'supervisor' => p.supervisor,
  'meter' => p.meter,
  'norms' => p.norms,
  _ => p.text(key),
};

/// Przy pierwszym otwarciu ekranu przenosi tam dane z ostatniego protokołu.
void seedProtocolData(AppData app) {
  if (app.settings.get('proto.seeded') == '1') return;
  final last = app.protocols.peek().firstOrNull;
  final from = last ?? Protocol(meter: 'Sonel MPI-520');
  for (final key in _keys) {
    if (app.settings.get('proto.$key').isEmpty) {
      app.settings.set('proto.$key', _valueOf(from, key));
    }
  }
  app.settings.set('proto.seeded', '1');
}

String _data(AppData app, String key) {
  final set = app.settings.get('proto.$key');
  // wykaz norm nie może zostać pusty przez przypadek
  return key == 'norms' && (set.isEmpty || set == olderDefaultNorms)
      ? defaultNorms
      : set;
}

/// Puste pole w ustawieniach nie kasuje tego, co jest w protokole.
bool differsFromData(AppData app, Protocol p) => _keys.any(
  (k) =>
      !isOwnChoice(app, p, k) &&
      _data(app, k).isNotEmpty &&
      _data(app, k) != _valueOf(p, k),
);

void applyProtocolData(AppData app, Protocol p) {
  // wybór innej osoby albo miernika w tym protokole zostaje
  final kept = {
    for (final key in _keys)
      if (isOwnChoice(app, p, key)) key,
  };
  for (final key in _keys.where((k) => !kept.contains(k))) {
    final v = _data(app, key);
    if (v.isEmpty) continue;
    switch (key) {
      case 'inspector':
        p.inspector = v;
      case 'supervisor':
        p.supervisor = v;
      case 'meter':
        p.meter = v;
      case 'norms':
        p.norms = v;
      default:
        p.extra[key] = v;
    }
  }
}

/// Nowy protokół z numerem i stałymi danymi.
Protocol blankProtocol(AppData app) {
  final last = app.protocols.peek().firstOrNull;
  final d = DateTime.now();
  final thisYear = app.protocols
      .peek(everyone: true)
      .where(
        (p) => DateTime.fromMillisecondsSinceEpoch(p.createdAt).year == d.year,
      );
  final p = Protocol(
    number:
        '${thisYear.length + 1}/${d.month.toString().padLeft(2, '0')}/${d.year}',
    meter: 'Sonel MPI-520',
  );
  // przyjęta granica ciągłości przechodzi do następnych protokołów
  if (last?.forms['limit.pe'] case final limit?) p.forms['limit.pe'] = limit;
  final seeded = app.settings.get('proto.seeded') == '1';
  for (final key in _keys) {
    var v = app.settings.get('proto.$key');
    if (v.isEmpty && !seeded && last != null) {
      v = _valueOf(last, key);
    }
    // stary wykaz domyślny, niezmieniony przez użytkownika
    if (key == 'norms' &&
        (v == previousDefaultNorms || v == olderDefaultNorms)) {
      v = '';
    }
    if (v.isEmpty) continue;
    switch (key) {
      case 'inspector':
        p.inspector = v;
      case 'supervisor':
        p.supervisor = v;
      case 'meter':
        p.meter = v;
      case 'norms':
        p.norms = v;
      default:
        p.extra[key] = v;
    }
  }
  // zalogowana osoba z imieniem na koncie mierzy sama
  final me = app.sync.personName;
  if (app.sync.role == 'worker' && me.isNotEmpty) {
    final person = people(
      app,
      'inspector',
    ).where((x) => x.name == me).firstOrNull;
    if (person != null) {
      usePerson(p, 'inspector', person);
    } else {
      p.inspector = me;
    }
  }
  return p;
}
