import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

/// Nazwa nadana różnicówce z urzędu, np. „Pomiar 1/1 (RCD)”.
bool autoRcdName(String name) =>
    RegExp(r'^(Pomiar|Punkt)?[\s\d/]*\(RCD\)$').hasMatch(name);

/// Kopia całego obwodu bez odczytów, pod nowym oznaczeniem. [links] zamienia
/// różnicówkę starą na nową, gdy kopiuje się razem z nią.
List<Circuit> copyBreaker(
  List<Circuit> all,
  Circuit of, [
  Map<String, String> links = const {},
]) {
  final points = pointsOf(all, of);
  final real = [
    for (final c in points)
      if (!isoOnly(c)) c,
  ];
  final source = real.isEmpty ? points.take(1).toList() : real;
  final symbol = nextSymbol(all);
  final made = <Circuit>[];
  final ids = {...links};
  for (final c in source) {
    final name = followingName([...all, ...made], c.name);
    final copy = c.blankCopy(name: name.isEmpty ? c.name : name, symbol: symbol)
      ..noLoop = real.isEmpty ? false : c.noLoop;
    // izolację mierzy się raz na nowy obwód
    copy.isoShared = made.isNotEmpty;
    ids[c.id] = copy.id;
    made.add(copy);
  }
  for (final (i, c) in source.indexed) {
    made[i]
      ..rcdShared = c.rcdShared
      ..rcdFrom = ids[c.rcdFrom] ?? c.rcdFrom;
  }
  return made;
}

/// Kopia różnicówki ze wszystkim, co za nią stoi, bez odczytów.
List<Circuit> copyDevice(List<Circuit> all, Circuit device) {
  final made = <Circuit>[];
  final done = <String>{};
  void branch(Circuit old, String above) {
    final copy = old.blankCopy(name: autoRcdName(old.name) ? '' : old.name)
      ..noLoop = true
      ..rcdShared = false
      ..isoShared = true
      ..rcdFrom = above;
    made.add(copy);
    for (final c in all) {
      if (rcdOnly(c)) {
        if (c.rcdFrom == old.id && c.id != old.id) branch(c, copy.id);
      } else if (rcdSource(all, c)?.id == old.id &&
          done.add(breakerKey(all, c))) {
        final circuit = copyBreaker([...all, ...made], c, {old.id: copy.id});
        for (final o in circuit) {
          if (o.rcdShared) o.rcdFrom = copy.id;
          if (o.rcbo) o.rcdFrom = copy.id;
        }
        // punkty za RCBO wskazują jego kopię, nie różnicówkę nad nim
        final rcbo = circuit.where((o) => o.rcbo).firstOrNull;
        if (rcbo != null) {
          for (final o in circuit) {
            if (o.rcdShared) o.rcdFrom = rcbo.id;
          }
        }
        made.addAll(circuit);
      }
    }
  }

  branch(device, device.rcdFrom);
  return made;
}
