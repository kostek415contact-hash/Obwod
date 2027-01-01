/// Szybkie dodawanie: kilka jednakowych punktów naraz, bez odczytów.
library;

import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/data/tree.dart';

/// Różnicówka nowych punktów: żadna, ta z poprzednich albo nowa, której
/// badanie dostaje własny punkt.
enum RcdChoice { none, same, fresh }

/// Ostatni punkt w tym miejscu, a gdy go nie ma, w całym protokole.
Circuit? lastAt(List<Circuit> all, String level, String room) =>
    all.where((c) => c.level == level && c.room == room).lastOrNull ??
    all.lastOrNull;

/// Punkt, po którym nowe dziedziczą różnicówkę.
Circuit? rcdSourceAt(List<Circuit> all, String level, String room) =>
    all
        .where((c) => c.hasRcd && c.level == level && c.room == room)
        .lastOrNull ??
    all.where((c) => c.hasRcd).lastOrNull;

/// Nazwy kolejnych punktów: „Płyta”, gdy jest jedna, inaczej z numerami.
List<String> batchNames(List<Circuit> all, String kind, int count) {
  if (count == 1 &&
      !all.any((c) => c.name == kind || c.name.startsWith('$kind '))) {
    return [kind];
  }
  final first = nextNumber(all, kind);
  return [for (var i = 0; i < count; i++) '$kind ${first + i}'];
}

/// Punkty do dopisania. [newCircuit] to nowy bezpiecznik, więc i jeden nowy
/// pomiar izolacji; bez niego punkty należą do obwodu poprzedniego.
List<Circuit> buildBatch(
  List<Circuit> all, {
  required String kind,
  required int count,
  String level = '',
  String room = '',
  String type = 'B',
  double? amps = 16,
  double? ia,
  int phases = 1,
  bool newCircuit = true,
  RcdChoice rcd = RcdChoice.none,
  int rcdMa = 30,
  String rcdType = 'AC',
}) {
  final previous = lastAt(all, level, room);
  final source = rcd == RcdChoice.same ? rcdSourceAt(all, level, room) : null;
  final ma = switch (rcd) {
    RcdChoice.none => null,
    RcdChoice.same => source?.rcdMa,
    RcdChoice.fresh => rcdMa,
  };
  final kindOfRcd = source?.rcdType ?? rcdType;
  final symbol = newCircuit ? nextSymbol(all) : previous?.symbol ?? '';
  Circuit make(String name) => Circuit(
    name: name,
    room: room,
    network: previous?.network ?? '',
    pen: previous?.pen ?? false,
    phases: phases,
    rcdMa: ma,
    rcdType: kindOfRcd,
    rcdMaker: source?.rcdMaker ?? '',
    rcdModel: source?.rcdModel ?? '',
    selective: source?.selective ?? false,
  )..level = level;
  return [
    if (rcd == RcdChoice.fresh)
      make('RCD $rcdMa mA')
        ..noLoop = true
        ..isoShared = true,
    for (final (i, name) in batchNames(all, kind, count).indexed)
      make(name)
        ..symbol = symbol
        ..type = type
        ..amps = amps
        ..ia = ia
        ..rcdShared = ma != null
        ..isoShared = !newCircuit || i > 0,
  ];
}

/// Punkt dopisany w tabeli: ustawienia ostatniego zwykłego punktu w tym
/// miejscu. Pusta [name] daje kolejny numer po poprzednim.
Circuit nextPoint(
  List<Circuit> all, {
  String level = '',
  String room = '',
  String name = '',
}) {
  final usual = all.where((c) => !rcdOnly(c));
  final here = usual.where((c) => c.level == level && c.room == room);
  final last = here.lastOrNull ?? usual.lastOrNull ?? all.lastOrNull;
  var called = name.trim();
  if (called.isEmpty) {
    called = last == null ? '' : followingName(all, last.name);
  } else if (!RegExp(r'\d$').hasMatch(called)) {
    called = batchNames(all, called, 1).single;
  }
  final c = last?.blankCopy(name: called) ?? Circuit(name: called);
  c.amps ??= c.ia == null ? 16 : null;
  // w nowym miejscu to zwykle inny obwód
  if (here.isEmpty) {
    c
      ..isoShared = false
      ..symbol = nextSymbol(all);
  }
  return c
    ..level = level
    ..room = room;
}
