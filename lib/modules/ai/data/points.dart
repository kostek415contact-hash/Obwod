import 'package:obwod/modules/ai/data/ollama.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Obwód rozpoznany z opisu albo zdjęcia. Nie ma w nim żadnych odczytów:
/// te pochodzą wyłącznie z miernika.
class PointGroup {
  PointGroup({
    this.floor = '',
    this.room = '',
    this.name = '',
    this.count = 1,
    this.curve = 'B',
    this.amps,
    this.phases = 1,
    this.rcd = '',
    this.rcdMa,
    this.rcdType = 'AC',
  });
  String floor, room, name, curve, rcd, rcdType;
  int count, phases;
  double? amps;
  int? rcdMa;

  String get summary => [
    [floor, room].where((s) => s.isNotEmpty).join(' / '),
    '$count × ${name.isEmpty ? 'punkt' : name}',
    '$curve${formatNumber(amps)}${phases == 3 ? ' 3-fazowy' : ''}',
    if (rcdMa != null) 'RCD $rcdMa mA typ $rcdType',
  ].where((s) => s.isNotEmpty).join(' · ');
}

const _string = {'type': 'string'};
const _integer = {'type': 'integer'};

const pointsSchema = {
  'type': 'object',
  'properties': {
    'groups': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'floor': _string,
          'room': _string,
          'name': _string,
          'count': _integer,
          'curve': _string,
          'amps': {'type': 'number'},
          'phases': _integer,
          'rcd': _string,
          'rcdMa': _integer,
          'rcdType': _string,
        },
        'required': ['name', 'count', 'curve', 'amps', 'phases', 'rcdMa'],
      },
    },
  },
  'required': ['groups'],
};

const _rules =
    'Jesteś pomocnikiem elektryka. Zwracasz wyłącznie JSON. Jedna grupa to '
    'jeden obwód (jedno zabezpieczenie nadprądowe). Pola: floor piętro albo '
    'budynek, room pomieszczenie, name nazwa punktu w liczbie pojedynczej, '
    'count liczba punktów w obwodzie, curve charakterystyka B, C albo D, amps '
    'prąd znamionowy, phases 1 albo 3, rcd oznaczenie wyłącznika '
    'różnicowoprądowego (ten sam wyłącznik to to samo oznaczenie), rcdMa prąd '
    'różnicowy w mA albo 0 bez RCD, rcdType AC, A, F, B albo B+. Czego nie '
    'podano, zostaw puste albo 0. Niczego nie zmyślaj i nie dodawaj wyników '
    'pomiarów.';

/// Tylko znane pola i sensowne wartości; reszta odpada.
List<PointGroup> readGroups(Map<String, dynamic> answer) {
  final list = answer['groups'];
  if (list is! List) return [];
  String text(Object? v) {
    final s = v is String ? v.replaceAll(RegExp(r'\s+'), ' ').trim() : '';
    return s.length > 60 ? s.substring(0, 60) : s;
  }

  num number(Object? v) => v is num && v.isFinite ? v : 0;
  final out = <PointGroup>[];
  var total = 0;
  for (final g in list.whereType<Map>()) {
    final count = number(g['count']).toInt().clamp(1, 100);
    if ((total += count) > 200) break;
    final curve = text(g['curve']).toUpperCase();
    final type = text(g['rcdType']).toUpperCase();
    final amps = number(g['amps']);
    final ma = number(g['rcdMa']).toInt();
    out.add(
      PointGroup(
        floor: text(g['floor']),
        room: text(g['room']),
        name: text(g['name']),
        count: count,
        curve: tripFactors.containsKey(curve) ? curve : 'B',
        amps: amps > 0 && amps <= 630 ? amps.toDouble() : null,
        phases: number(g['phases']) == 3 ? 3 : 1,
        rcd: text(g['rcd']),
        rcdMa: const [10, 30, 100, 300, 500].contains(ma) ? ma : null,
        rcdType: const ['AC', 'A', 'F', 'B', 'B+'].contains(type) ? type : 'AC',
      ),
    );
  }
  return out;
}

/// Punkty do protokołu: izolacja raz na obwód, RCD raz na wyłącznik.
List<Circuit> buildPoints(List<PointGroup> groups, Protocol p) {
  final free = int.parse(nextSymbol(p.circuits).substring(1));
  final tested = <String>{};
  final used = [...p.circuits];
  final out = <Circuit>[];
  for (final (i, g) in groups.indexed) {
    final first = g.name.isEmpty || (g.count == 1 && !_taken(used, g.name))
        ? null
        : nextNumber(used, g.name);
    for (var n = 0; n < g.count; n++) {
      final c = Circuit(
        floor: g.floor,
        room: g.room,
        name: first == null ? g.name : '${g.name} ${first + n}',
        symbol: 'F${free + i}',
        type: g.curve,
        amps: g.amps,
        phases: g.phases,
        rcdMa: g.rcdMa,
        rcdType: g.rcdType,
      )..isoShared = n > 0;
      if (c.hasRcd) {
        c.rcdShared = !tested.add('${g.rcd}|${g.rcdMa}|${g.rcdType}');
      }
      out.add(c);
      used.add(c);
    }
  }
  return out;
}

bool _taken(List<Circuit> all, String name) =>
    all.any((c) => c.name == name || c.name.startsWith('$name '));

Future<List<PointGroup>> pointsFromText(Ollama ai, String text) async =>
    readGroups(
      parseAnswer(
        await ai.ask(
          _rules,
          'Zamień opis instalacji na obwody.\n\n$text',
          schema: pointsSchema,
        ),
      ),
    );

Future<List<PointGroup>> pointsFromPhoto(
  Ollama ai,
  List<int> image,
) async => readGroups(
  parseAnswer(
    await ai.ask(
      _rules,
      'To zdjęcie rozdzielnicy. Idź od lewego górnego rogu, rząd po rzędzie. '
      'Dla każdego wyłącznika nadprądowego podaj jedną grupę z count 1. '
      'W name wpisz opis obwodu z naklejki, a gdy go nie widać, „Obwód” z '
      'kolejnym numerem. Wyłączników, których prądu nie da się odczytać, '
      'nie zgaduj: amps 0.',
      image: image,
      schema: pointsSchema,
    ),
  ),
);

/// Zalecenia na podstawie usterek, które wyliczył program. Do modelu nie idą
/// dane klienta.
Future<String> adviceFor(Ollama ai, List<String> faults) => ai.ask(
  'Jesteś elektrykiem sporządzającym protokół po polsku. Dla podanych usterek '
  'napisz krótkie zalecenia, po jednym w wierszu, prostym technicznym '
  'językiem. Nie oceniaj instalacji, nie dodawaj usterek ani wartości, których '
  'nie ma na liście. Bez wstępu i bez formatowania.',
  faults.join('\n'),
);
