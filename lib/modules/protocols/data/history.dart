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
Circuit? previousPoint(Protocol p, Circuit c, List<Protocol> older) {
  if (c.name.isEmpty) return null;
  for (final o in older) {
    for (final was in o.circuits) {
      if (was.name == c.name &&
          was.level == c.level &&
          was.room == c.room &&
          was.zs != null) {
        return was;
      }
    }
  }
  return null;
}

/// „Zostaw, zmierzyłem tak”: pamiętany jest potwierdzony odczyt, więc po jego
/// zmianie ostrzeżenie może wrócić.
String oddKey(Circuit c) => 'odd.${c.id}';

void keepReading(Protocol p, Circuit c) =>
    p.forms[oddKey(c)] = formatNumber(c.zs, 3);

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
    added.add(
      c.blankCopy(name: c.name, symbol: symbol)
        ..network = from.networkOf(c)
        ..rcdShared = c.rcdShared
        ..isoShared = c.isoShared,
    );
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
