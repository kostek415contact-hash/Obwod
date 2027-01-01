import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/data/tree.dart';

/// Wcześniejsze protokoły tego samego klienta, od najnowszego.
List<Protocol> earlier(Protocol p, Iterable<Protocol> all) => [
  for (final o in all)
    if (o.id != p.id &&
        p.clientId != null &&
        o.clientId == p.clientId &&
        o.createdAt <= p.createdAt)
      o,
]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

/// Ten sam punkt z poprzedniego badania: to samo miejsce i nazwa. Tylko do
/// podglądu, nigdy nie trafia do nowych wyników.
Circuit? previousPoint(
  Protocol p,
  Circuit c,
  List<Protocol> older, [
  Reading reading = Reading.loop,
]) {
  if (c.name.isEmpty) return null;
  for (final o in older) {
    for (final was in o.circuits) {
      if (was.name == c.name &&
          was.level == c.level &&
          was.room == c.room &&
          _mark(was, reading) != null) {
        return was;
      }
    }
  }
  return null;
}

/// Pomiary, dla których program podpowiada nietypowy wynik.
enum Reading { loop, rcd, insulation }

/// Odczyt jako tekst albo null, gdy nie zmierzono.
String? _mark(Circuit c, Reading reading) => switch (reading) {
  Reading.loop => c.zs == null ? null : formatNumber(c.zs, 3),
  Reading.rcd =>
    c.rcdTime == null
        ? null
        : '${formatNumber(c.rcdTime, 3)}/${formatNumber(c.rcdTrip, 3)}',
  Reading.insulation =>
    c.iso.isEmpty
        ? null
        : [for (final k in c.iso.keys.toList()..sort()) c.iso[k]].join('/'),
};

/// „Zostaw, zmierzyłem tak”: pamiętany jest potwierdzony odczyt, więc po jego
/// zmianie ostrzeżenie może wrócić.
String oddKey(Circuit c, [Reading reading = Reading.loop]) =>
    reading == Reading.loop ? 'odd.${c.id}' : 'odd.${reading.name}.${c.id}';

void keepReading(Protocol p, Circuit c, [Reading reading = Reading.loop]) =>
    p.forms[oddKey(c, reading)] = _mark(c, reading) ?? '';

/// Najsłabsza para żył; null bez pomiaru.
double? _weakest(Circuit c) {
  final all = [for (final v in c.iso.values) ?parseInsulation(v)]..sort();
  return all.firstOrNull;
}

/// Podpowiedź o nietypowym wyniku RCD. Progi nie wynikają z normy.
String? unusualRcd(Protocol p, Circuit c, {Circuit? previous}) {
  final t = c.rcdTime;
  if (t == null || p.forms[oddKey(c, Reading.rcd)] == _mark(c, Reading.rcd)) {
    return null;
  }
  if (t > 0 && t < 5) {
    return 'Czas ${formatNumber(t)} ms jest bardzo krótki. Sprawdź, czy nie '
        'zgubiło się zero.';
  }
  final was = previous?.rcdTime;
  if (was != null && t > was * 2 && t - was > 20) {
    return 'Poprzednio ${formatNumber(was)} ms, teraz ${formatNumber(t)} ms.';
  }
  final trip = c.rcdTrip, before = previous?.rcdTrip, rated = c.rcdMa;
  if (trip != null &&
      before != null &&
      rated != null &&
      (trip - before).abs() > rated * 0.3) {
    return 'Prąd zadziałania był ${formatNumber(before)} mA, teraz '
        '${formatNumber(trip)} mA.';
  }
  return null;
}

/// Podpowiedź o nietypowej izolacji: dużo mniej niż obok albo niż ostatnio.
String? unusualIso(Protocol p, Circuit c, {Circuit? previous}) {
  final r = _weakest(c);
  if (r == null ||
      r >= 100 ||
      p.forms[oddKey(c, Reading.insulation)] == _mark(c, Reading.insulation)) {
    return null;
  }
  final others = [
    for (final o in p.circuits)
      if (o.id != c.id) ?_weakest(o),
  ]..sort();
  if (others.length >= 2 && r * 10 <= others[others.length ~/ 2]) {
    return '${formatNumber(r)} MΩ, a w innych obwodach zwykle '
        '${formatNumber(others[others.length ~/ 2])} MΩ. Sprawdź odbiorniki '
        'i zaciski.';
  }
  final was = previous == null ? null : _weakest(previous);
  if (was != null && r * 10 <= was) {
    return 'Poprzednio ${formatNumber(was)} MΩ, teraz ${formatNumber(r)} MΩ.';
  }
  return null;
}

/// Wszystkie podpowiedzi dla punktu, każda ze swoim rodzajem pomiaru.
Iterable<(Reading, String)> unusualOf(
  Protocol p,
  Circuit c,
  List<Protocol> older,
) sync* {
  Circuit? was(Reading r) => previousPoint(p, c, older, r);
  if (unusualZs(p, c, previous: was(Reading.loop)?.zs) case final why?) {
    yield (Reading.loop, why);
  }
  if (unusualRcd(p, c, previous: was(Reading.rcd)) case final why?) {
    yield (Reading.rcd, why);
  }
  if (unusualIso(p, c, previous: was(Reading.insulation)) case final why?) {
    yield (Reading.insulation, why);
  }
}

/// Uwaga o nietypowym Zs albo null. To podpowiedź do sprawdzenia odczytu: nie
/// zmienia oceny i nie wynika z normy.
String? unusualZs(Protocol p, Circuit c, {double? previous}) {
  final z = c.zs;
  if (z == null || p.forms[oddKey(c)] == formatNumber(z, 3)) return null;
  bool far(double from) => from > 0 && z > from * 2 && z - from > 0.3;
  final near = [
    for (final o in p.circuits)
      if (o.id != c.id &&
          o.zs != null &&
          (c.symbol.isNotEmpty
              ? o.symbol == c.symbol
              : o.level == c.level && o.room == c.room))
        o.zs!,
  ]..sort();
  if (near.length >= 2) {
    final middle = near[near.length ~/ 2];
    if (far(middle)) {
      final range = '${formatNumber(near.first)}–${formatNumber(near.last)} Ω';
      return z >= middle * 8
          ? 'Sprawdź przecinek: ${formatNumber(z)} Ω, a obok $range.'
          : '${formatNumber(z)} Ω, a w pobliskich punktach $range. '
                'Sprawdź odczyt i zaciski.';
    }
  }
  if (previous != null && far(previous)) {
    return 'Poprzednio w tym punkcie ${formatNumber(previous)} Ω, '
        'teraz ${formatNumber(z)} Ω.';
  }
  return null;
}

/// Punkty z wybranych miejsc starego protokołu, bez odczytów i uwag. Pomija
/// te, które już są (to samo miejsce i nazwa). Oznaczenia obwodów, które
/// kolidują z obecnymi, dostają nowe numery.
List<Circuit> copyPoints(Protocol from, Protocol to, Set<String> places) {
  String key(Circuit c) => '${c.level}\n${c.room}\n${c.name}';
  final have = {
    for (final c in to.circuits)
      if (c.name.isNotEmpty) key(c),
  };
  final taken = {for (final c in to.circuits) c.symbol};
  final renamed = <String, String>{};
  final added = <Circuit>[];
  // stary znak punktu -> nowy, dla połączeń z różnicówką
  final copied = <String, Circuit>{};
  for (final c in from.ordered) {
    if (!places.contains(placeName(c.level, c.room))) continue;
    if (have.contains(key(c))) continue;
    var symbol = c.symbol;
    if (symbol.isNotEmpty && taken.contains(symbol)) {
      symbol = renamed.putIfAbsent(
        c.symbol,
        () => nextSymbol([...to.circuits, ...from.circuits, ...added]),
      );
    }
    final copy = c.blankCopy(name: c.name, symbol: symbol)
      ..network = from.networkOf(c)
      ..rcdShared = c.rcdShared
      ..noLoop = c.noLoop
      ..isoShared = c.isoShared;
    added.add(copy);
    copied[c.id] = copy;
  }
  for (final e in copied.entries) {
    final source = from.circuits
        .where((o) => o.id == e.key)
        .firstOrNull
        ?.rcdFrom;
    e.value.rcdFrom = copied[source]?.id ?? '';
  }
  return added;
}

/// Lista punktów do arkusza (CSV ze średnikami), bez odczytów.
String pointList(Protocol p) {
  String cell(String v) {
    // arkusz nie może potraktować nazwy jak formuły
    final safe = v.startsWith(RegExp(r'[=+\-@\t\r]')) ? "'$v" : v;
    return safe.contains(RegExp('[;"\r\n]'))
        ? '"${safe.replaceAll('"', '""')}"'
        : safe;
  }

  String line(List<String> cells) => cells.map(cell).join(';');
  return [
    line(const [
      'Lp.',
      'Budynek',
      'Piętro',
      'Pomieszczenie',
      'Punkt',
      'Obwód',
      'Zabezpieczenie',
      'RCD',
      'Układ',
    ]),
    for (final (i, c) in p.ordered.indexed)
      line([
        '${i + 1}',
        c.building,
        c.floor,
        c.room,
        c.name,
        c.symbol,
        protectionLabel(c.type, formatNumber(c.amps ?? c.ia)),
        c.hasRcd ? '${c.rcdMa} mA ${c.rcdType}' : '',
        p.networkOf(c),
      ]),
  ].join('\r\n');
}
