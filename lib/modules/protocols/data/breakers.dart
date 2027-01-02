/// Obwód to jeden bezpiecznik (oznaczenie F1, F2…): ma zabezpieczenie,
/// izolację i różnicówkę, a pod nim jest wiele punktów z własnym Zs i R PE.
/// Punkty zostają na tej samej liście co dotąd.
library;

import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/data/tree.dart';

/// Różnicówka, za którą stoi cały obwód. Punkt za RCBO tego samego obwodu
/// liczy się do tego, co jest nad RCBO.
Circuit? _above(List<Circuit> all, Circuit c) {
  final source = rcdSource(all, c);
  if (source != null && !rcdOnly(source) && source.symbol == c.symbol) {
    return rcdSource(all, source);
  }
  return source;
}

/// Punkty o tym samym kluczu należą do jednego obwodu. Inne zabezpieczenie
/// albo inna różnicówka to inny obwód, nawet przy tym samym oznaczeniu.
String breakerKey(List<Circuit> all, Circuit c) => c.symbol.isEmpty
    ? 'punkt ${c.id}'
    : [
        c.board,
        c.symbol,
        c.type,
        c.amps,
        c.ia,
        c.phases,
        _above(all, c)?.id ?? '',
      ].join('|');

/// Wszystkie punkty obwodu, w którym jest [c].
List<Circuit> pointsOf(List<Circuit> all, Circuit c) {
  if (rcdOnly(c)) return [c];
  final key = breakerKey(all, c);
  return [
    for (final o in all)
      if (!rcdOnly(o) && breakerKey(all, o) == key) o,
  ];
}

bool _read(Circuit c) => c.iso.isNotEmpty || c.riso != null;

/// Punkt, w którym zapisana jest izolacja obwodu.
Circuit isolationOf(List<Circuit> points) =>
    points.where(_read).firstOrNull ??
    points.where((c) => !c.isoShared).firstOrNull ??
    points.first;

/// Punkt z badaniem RCBO tego obwodu, jeśli to aparat z różnicówką.
Circuit? rcboOf(List<Circuit> points) =>
    points.where((c) => c.testsRcd).firstOrNull;

/// Wspólna nazwa punktów: „Gniazdo” dla „Gniazdo 1”, „Gniazdo 2”.
String breakerTitle(List<Circuit> all) {
  final real = all.where((c) => !isoOnly(c)).toList();
  // sam pomiar izolacji nosi swoją nazwę
  if (real.isEmpty) {
    return [
      all.first.symbol,
      all.first.name,
    ].where((s) => s.isNotEmpty).join(' · ');
  }
  final points = real;
  final stems = {
    for (final c in points) c.name.replaceFirst(RegExp(r'\s+\d+$'), '').trim(),
  };
  var name = stems.length == 1 ? stems.single : '';
  // nazwy z miernika nic nie mówią: obwód nazywa jego pomiar izolacji
  final record = all.where(isoOnly).firstOrNull;
  if (record != null && (name.isEmpty || name.startsWith('Pomiar'))) {
    name = record.name;
  }
  return [points.first.symbol, name].where((s) => s.isNotEmpty).join(' · ');
}

/// [c] dostaje zabezpieczenie i różnicówkę obwodu [points].
void _takeOver(List<Circuit> all, Circuit c, List<Circuit> points) {
  final head = points.first;
  c
    ..symbol = head.symbol
    ..type = head.type
    ..amps = head.amps
    ..ia = head.ia
    ..phases = head.phases
    ..maker = head.maker
    ..breaker = head.breaker
    ..testVoltage = head.testVoltage
    ..board = head.board
    ..rcbo = false;
  final rcbo = rcboOf(points);
  final source = rcbo ?? rcdSource(all, head);
  source == null ? unlinkRcd(c) : linkRcd(c, source);
}

void _mark(List<Circuit> all, Circuit head) {
  if (head.symbol.isNotEmpty) return;
  head
    ..symbol = nextSymbol(all)
    ..isoShared = false;
}

/// Nowy punkt na końcu obwodu, w którym jest [of].
Circuit addPoint(
  List<Circuit> all,
  Circuit of, {
  String name = '',
  double? zs,
  double? pe,
}) {
  _mark(all, of);
  final points = pointsOf(all, of);
  final last = points.last;
  final called = name.trim().isEmpty
      ? (isoOnly(last) ? 'Punkt 1' : followingName(all, last.name))
      : name.trim();
  final c = last.blankCopy(name: called)
    ..noLoop = false
    ..zs = zs
    ..pe = pe;
  _takeOver(all, c, points);
  all.insert(all.indexOf(last) + 1, c);
  return c;
}

/// Przenosi [moving] do obwodu, w którym jest [target]. Odczyty zostają przy
/// punktach; RCBO z własnymi wynikami nie da się wchłonąć.
void joinBreaker(List<Circuit> all, List<Circuit> moving, Circuit target) {
  if (rcdOnly(target)) return;
  _mark(all, target);
  // sam pomiar izolacji nie ma zabezpieczenia: przychodzi z punktami
  final set = moving.where((c) => c.amps != null || c.ia != null).firstOrNull;
  if (target.amps == null && target.ia == null && set != null) {
    target
      ..type = set.type
      ..amps = set.amps
      ..ia = set.ia
      ..phases = set.phases
      ..maker = set.maker
      ..breaker = set.breaker;
  }
  // wpis z samą izolacją nie wie, za którą różnicówką stoi obwód
  if (isoOnly(target) && !target.hasRcd) {
    final from = moving.map((c) => rcdSource(all, c)).nonNulls.firstOrNull;
    if (from != null) {
      linkRcd(target, from);
      target.board = from.board;
    }
  }
  final points = pointsOf(all, target);
  for (final c in moving) {
    if (rcdOnly(c) || points.contains(c)) continue;
    if (c.testsRcd && hasRcdReading(c)) continue;
    _takeOver(all, c, points);
    c.isoShared = !_read(c);
  }
  isolationOf(points).isoShared = false;
  balanceInsulation(all);
}

/// Punkt wychodzi z obwodu i dostaje własny bezpiecznik.
void leaveBreaker(List<Circuit> all, Circuit c) {
  final rest = [
    for (final o in pointsOf(all, c))
      if (o.id != c.id) o,
  ];
  if (rest.isNotEmpty) moveInsulation(c, rest);
  final source = rcdSource(all, c);
  if (!c.testsRcd && source != null && !rcdOnly(source)) {
    // był za RCBO tego obwodu: zostaje pod tym, co nad nim
    final above = rcdSource(all, source);
    above == null ? unlinkRcd(c) : linkRcd(c, above);
  }
  c
    ..symbol = nextSymbol(all)
    ..isoShared = false;
  balanceInsulation(all);
}

/// Po zmianie zabezpieczenia albo różnicówki w [c] reszta obwodu dostaje to
/// samo. [points] to skład obwodu sprzed zmiany.
void spreadBreaker(List<Circuit> all, Circuit c, List<Circuit> points) {
  final others = [
    for (final o in points)
      if (o.id != c.id) o,
  ];
  for (final o in others) {
    o
      ..symbol = c.symbol
      ..type = c.type
      ..amps = c.amps
      ..ia = c.ia
      ..phases = c.phases
      ..maker = c.maker
      ..breaker = c.breaker
      ..board = c.board
      ..network = c.network
      ..pen = c.pen
      ..selv = c.selv
      ..testVoltage = c.testVoltage;
    if (o.testsRcd) {
      // to jest RCBO obwodu: zmienia się tylko to, co nad nim
      o.rcdFrom = c.rcdFrom;
      continue;
    }
    final source = c.testsRcd ? c : rcdSource(all, c);
    source == null ? unlinkRcd(o) : linkRcd(o, source);
  }
}
