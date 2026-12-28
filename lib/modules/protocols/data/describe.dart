/// Opis słowami → obwody. Stałe reguły, bez modelu i bez sieci: ten sam opis
/// daje zawsze ten sam wynik. Odczytów nie wpisuje.
library;

import 'package:obwod/modules/protocols/data/protocols.dart';

/// Jeden obwód z opisu.
class PointGroup {
  PointGroup({
    this.floor = '',
    this.room = '',
    this.name = '',
    this.count = 1,
    this.curve = '',
    this.amps,
    this.phases = 1,
  });
  String floor, room, name, curve;
  int count, phases;
  double? amps;
  String rcd = '', rcdType = 'AC';
  int? rcdMa;

  /// Zabezpieczenia nie było w opisie, przyjęto typowe.
  bool assumed = false;

  String get summary => [
    [floor, room].where((s) => s.isNotEmpty).join(' / '),
    '$count × $name',
    '$curve${formatNumber(amps)}${phases == 3 ? ' 3-fazowy' : ''}',
    if (rcdMa != null) 'RCD $rcdMa mA typ $rcdType',
  ].where((s) => s.isNotEmpty).join(' · ');
}

typedef Described = ({List<PointGroup> groups, List<String> unknown});

typedef _Device = ({String name, String curve, double amps, int phases});

_Device _d(String name, [double amps = 16, int phases = 1]) =>
    (name: name, curve: 'B', amps: amps, phases: phases);

/// Początki słów, więc pasują wszystkie odmiany.
final _devices = <String, _Device>{
  'gniazd': _d('Gniazdo'),
  'oswietlen': _d('Oświetlenie', 10),
  'swiatl': _d('Oświetlenie', 10),
  'lamp': _d('Oświetlenie', 10),
  'plyt': _d('Płyta'),
  'indukc': _d('Płyta'),
  'piekarnik': _d('Piekarnik'),
  'pralk': _d('Pralka'),
  'zmywark': _d('Zmywarka'),
  'lodowk': _d('Lodówka'),
  'suszark': _d('Suszarka'),
  'mikrofal': _d('Mikrofalówka'),
  'okap': _d('Okap'),
  'bojler': _d('Bojler'),
  'podgrzewacz': _d('Podgrzewacz'),
  'pomp': _d('Pompa'),
  'hydrofor': _d('Hydrofor'),
  'bram': _d('Brama'),
  'rolet': _d('Rolety', 10),
  'klimatyz': _d('Klimatyzacja'),
  'rekuperat': _d('Rekuperator'),
  'ladowar': _d('Ładowarka'),
  'grzejnik': _d('Grzejnik'),
  'piec': _d('Piec'),
  'sila': _d('Gniazdo siłowe', 16, 3),
  'silow': _d('Gniazdo siłowe', 16, 3),
};

const _rooms = <String, String>{
  'kuchni': 'Kuchnia',
  'salon': 'Salon',
  'lazien': 'Łazienka',
  'przedpok': 'Przedpokój',
  'pokoj': 'Pokój',
  'sypialn': 'Sypialnia',
  'korytarz': 'Korytarz',
  'wiatrolap': 'Wiatrołap',
  'garaz': 'Garaż',
  'kotlow': 'Kotłownia',
  'pralni': 'Pralnia',
  'spizar': 'Spiżarnia',
  'jadaln': 'Jadalnia',
  'gabinet': 'Gabinet',
  'toale': 'Toaleta',
  'wc': 'WC',
  'taras': 'Taras',
  'balkon': 'Balkon',
  'ogrod': 'Ogród',
  'warsztat': 'Warsztat',
  'biur': 'Biuro',
  'klatk': 'Klatka schodowa',
  'schod': 'Schody',
};

const _floors = <String, String>{
  'parter': 'Parter',
  'piwnic': 'Piwnica',
  'poddasz': 'Poddasze',
  'strych': 'Strych',
  'pietr': 'Piętro',
};

const _numbers = <String, int>{
  'jeden': 1, 'jedno': 1, 'jedna': 1, 'dwa': 2, 'dwie': 2, 'trzy': 3, //
  'cztery': 4, 'pięć': 5, 'sześć': 6, 'szesc': 6, 'siedem': 7, 'osiem': 8,
  'dziewięć': 9, 'dziewiec': 9, 'dziesięć': 10, 'dziesiec': 10,
  'jedenaście': 11, 'dwanaście': 12, 'pierwsze': 1, 'pierwszym': 1,
  'drugie': 2, 'drugim': 2,
};

/// Słowa, które nic nie zmieniają.
const _skip = {
  'i', 'oraz', 'w', 'we', 'na', 'z', 'ze', 'po', 'za', 'do', 'od', 'a', //
  'szt', 'sztuk', 'sztuki', 'sztuka', 'punkt', 'punkty', 'punktow', 'tam',
  'jest', 'sa', 'ma', 'typ', 'wspolny', 'wylacznik', 'zabezpieczenie',
  'garazowa', 'garazowej',
};

const _rcdRatings = [10, 30, 100, 300, 500];

const _marks = {
  'ą': 'a', 'ć': 'c', 'ę': 'e', 'ł': 'l', 'ń': 'n', //
  'ó': 'o', 'ś': 's', 'ż': 'z', 'ź': 'z',
};

String _plain(String s) => s.split('').map((c) => _marks[c] ?? c).join();

/// Czy słowa różnią się najwyżej jedną literą.
bool _close(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  final restA = a.substring(i), restB = b.substring(i);
  if (restA.isEmpty || restB.isEmpty) return true;
  // przestawione sąsiednie litery
  if (restA.length == restB.length &&
      restA.length > 1 &&
      restA[0] == restB[1] &&
      restA[1] == restB[0] &&
      restA.substring(2) == restB.substring(2)) {
    return true;
  }
  return restA.substring(1) == restB.substring(1) ||
      restA.substring(1) == restB ||
      restA == restB.substring(1);
}

/// Wartość dla słowa: po początku, a dla dłuższych także z jedną literówką.
T? _find<T>(Map<String, T> table, String word) {
  for (final e in table.entries) {
    if (word.startsWith(e.key)) return e.value;
  }
  if (word.length < 5) return null;
  for (final e in table.entries) {
    final k = e.key;
    if (k.length < 5) continue;
    for (var n = k.length - 1; n <= k.length + 1; n++) {
      if (n <= word.length && _close(word.substring(0, n), k)) return e.value;
    }
  }
  return null;
}

List<String> _split(String text) {
  var s = text.toLowerCase();
  s = s.replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}');
  s = s.replaceAll(RegExp(r'\n|;|\.(?!\d)'), ' | ').replaceAll(',', ' , ');
  s = s.replaceAll(RegExp(r'[-–:()/]'), ' ');
  s = s.replaceAllMapped(RegExp(r'(?<![\wąćęłńóśżź])x\s?(\d)'), (m) => m[1]!);
  s = s.replaceAllMapped(
    RegExp(r'(?<![\wąćęłńóśżź])([bcd])\s?(\d{1,3})(?![\d.])'),
    (m) => ' spec:${m[1]}:${m[2]} ',
  );
  s = s.replaceAllMapped(
    RegExp(r'(\d)\s*(x(?![a-z])|ma(?![a-z])|a(?![a-z])|f(?![a-z]))'),
    (m) => m[2] == 'x' ? '${m[1]} ' : '${m[1]} ${m[2]}',
  );
  return s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
}

Described describe(String text) {
  final raw = _split(text);
  final words = [for (final t in raw) _plain(t)];
  final groups = <PointGroup>[];
  final unknown = <String>[];
  final noRcd = <PointGroup>{};
  final counted = <PointGroup>{};
  final labels = <String>{};

  var floor = '', room = '';
  PointGroup? open;
  int? count;
  String curve = '';
  double? amps;
  var phases = 1;
  ({String label, int ma, String type})? rcd;
  var second = 0;

  String word(int i) => i >= 0 && i < words.length ? words[i] : '';
  bool isDevice(int i) => _find(_devices, word(i)) != null;

  /// Czy dalej, po słowach bez znaczenia, stoi urządzenie.
  bool deviceAhead(int i) {
    for (var j = i + 1; j < words.length && j < i + 5; j++) {
      if (isDevice(j)) return true;
      final w = word(j);
      final part =
          _skip.contains(w) || w.startsWith('spec:') || w.contains('faz');
      if (!part && int.tryParse(w) == null) return false;
    }
    return false;
  }

  void close() {
    final g = open;
    if (g == null) return;
    if (g.amps == null) {
      final d = _devices.values.firstWhere((d) => d.name == g.name);
      g
        ..curve = d.curve
        ..amps = d.amps
        ..assumed = true;
    }
    groups.add(g);
    open = null;
  }

  void protect(PointGroup g) {
    final r = rcd;
    if (r == null || noRcd.contains(g)) return;
    g
      ..rcd = r.label
      ..rcdMa = r.ma
      ..rcdType = r.type;
  }

  /// „3 fazy” po urządzeniu dotyczy jego, przed urządzeniem następnego.
  void three(int i) {
    final g = open;
    if (g != null && !deviceAhead(i)) {
      g.phases = 3;
    } else {
      phases = 3;
    }
  }

  /// Czyta „rcd 30 mA typ A” od pozycji [i]; zwraca ostatnie zużyte słowo.
  int readRcd(int i) {
    int? ma;
    var type = '';
    var j = i;
    while (j + 1 < words.length) {
      final w = word(j + 1);
      final n = int.tryParse(w);
      if (w == 'typ' || w == 'ma') {
        j++;
      } else if (n != null && !isDevice(j + 2)) {
        if (_rcdRatings.contains(n)) ma ??= n;
        j++;
        if (word(j + 1) == 'a') {
          j++;
          if (word(j + 1) != 'typ') type = type.isEmpty ? 'A' : type;
        }
      } else if (const ['a', 'ac', 'f', 'b', 'b+'].contains(w) &&
          (word(j) == 'typ' || word(j) == 'ma' || w != 'a')) {
        type = w.toUpperCase();
        j++;
      } else {
        break;
      }
    }
    if (word(i - 1) == 'drugi') second++;
    final r = (
      label: '$second|${ma ?? 30}|${type.isEmpty ? 'AC' : type}',
      ma: ma ?? 30,
      type: type.isEmpty ? 'AC' : type,
    );
    rcd = r;
    labels.add(r.label);
    if (open != null) protect(open!);
    return j;
  }

  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    if (w == ',') continue;
    if (w == '|') {
      close();
      count = null;
      curve = '';
      amps = null;
      phases = 1;
      continue;
    }
    if (w.startsWith('spec:')) {
      final parts = w.split(':');
      final c = parts[1].toUpperCase(), a = double.parse(parts[2]);
      final g = open;
      final forNext = word(i - 1) == ',' && deviceAhead(i);
      if (g != null && g.amps == null && !forNext) {
        g
          ..curve = c
          ..amps = a;
      } else {
        curve = c;
        amps = a;
      }
      continue;
    }
    if (w.startsWith('rcd') ||
        w.startsWith('roznicow') ||
        (int.tryParse(w) != null && word(i + 1) == 'ma')) {
      if (word(i - 1) == 'bez') {
        final g = open;
        if (g != null) {
          noRcd.add(g);
          g
            ..rcdMa = null
            ..rcd = '';
        } else {
          rcd = null;
        }
      } else {
        i = readRcd(int.tryParse(w) == null ? i : i - 1);
      }
      continue;
    }
    if (w == 'bez' || w == 'drugi' && word(i + 1).startsWith('r')) continue;
    if (w.startsWith('trojfaz') || w.startsWith('trzyfaz')) {
      three(i);
      continue;
    }
    if (w.startsWith('jednofaz')) continue;
    // „pięć” to liczba, „piec” urządzenie, chyba że stoi przed innym
    var n = int.tryParse(w) ?? _numbers[raw[i]];
    if (raw[i] == 'piec' && isDevice(i + 1)) n = 5;
    if (n != null) {
      final next = word(i + 1);
      if (next.startsWith('faz') || next == 'f') {
        if (n == 3) three(i + 1);
        i++;
      } else if (next.startsWith('pietr')) {
        close();
        floor = '$n piętro';
        room = '';
        i++;
      } else if (next == 'a') {
        amps = n.toDouble();
        curve = 'B';
        if (open != null && open!.amps == null && !deviceAhead(i + 1)) {
          open!
            ..curve = curve
            ..amps = amps;
          amps = null;
          curve = '';
        }
        i++;
      } else if (deviceAhead(i)) {
        count = n.clamp(1, 100);
      } else if (open != null && !counted.contains(open)) {
        open!.count = n.clamp(1, 100);
        counted.add(open!);
      } else {
        unknown.add(raw[i]);
      }
      continue;
    }
    if (_skip.contains(w) || w.startsWith('faz')) continue;

    final floorName = _find(_floors, w);
    final roomName = floorName == null ? _find(_rooms, w) : null;
    if (floorName != null || roomName != null) {
      // „gniazda w kuchni”: miejsce należy do punktu przed nim
      final after =
          open != null && const ['w', 'we', 'na'].contains(word(i - 1));
      if (!after) close();
      if (floorName != null) {
        floor = floorName;
        room = '';
        if (after) open!.floor = floor;
      } else {
        var name = roomName!;
        final next = word(i + 1);
        if (next.startsWith('dzieck') || next.startsWith('dzieci')) {
          name = '$name dziecka';
          i++;
        } else if (int.tryParse(next) != null && !deviceAhead(i + 1)) {
          name = '$name $next';
          i++;
        }
        room = name;
        if (after) open!.room = room;
      }
      continue;
    }

    final device = _find(_devices, w);
    if (device != null) {
      // „gniazdo siłowe” to jeden punkt
      if (device.phases == 3 && open != null && open!.name == 'Gniazdo') {
        open!
          ..name = device.name
          ..phases = 3;
        continue;
      }
      close();
      final g = PointGroup(
        floor: floor,
        room: room,
        name: device.name,
        count: count ?? 1,
        curve: curve,
        amps: amps,
        phases: phases == 3 ? 3 : device.phases,
      );
      if (count != null) counted.add(g);
      protect(g);
      open = g;
      count = null;
      curve = '';
      amps = null;
      phases = 1;
      continue;
    }
    unknown.add(raw[i]);
  }
  close();

  // jeden wyłącznik w całym opisie chroni też punkty wymienione przed nim
  if (labels.length == 1) {
    for (final g in groups) {
      if (g.rcdMa == null) protect(g);
    }
  }
  return (groups: groups, unknown: unknown);
}

/// Punkty do protokołu: izolacja raz na obwód, RCD raz na wyłącznik.
List<Circuit> buildPoints(List<PointGroup> groups, Protocol p) {
  final free = int.parse(nextSymbol(p.circuits).substring(1));
  final tested = <String>{};
  final used = [...p.circuits];
  final out = <Circuit>[];
  bool taken(String name) =>
      used.any((c) => c.name == name || c.name.startsWith('$name '));
  for (final (i, g) in groups.indexed) {
    final first = g.count == 1 && !taken(g.name)
        ? null
        : nextNumber(used, g.name);
    for (var n = 0; n < g.count; n++) {
      final c = Circuit(
        floor: g.floor,
        room: g.room,
        name: first == null ? g.name : '${g.name} ${first + n}',
        symbol: 'F${free + i}',
        type: g.curve.isEmpty ? 'B' : g.curve,
        amps: g.amps,
        phases: g.phases,
        rcdMa: g.rcdMa,
        rcdType: g.rcdType,
        network: used.lastOrNull?.network ?? '',
      )..isoShared = n > 0;
      if (c.hasRcd) c.rcdShared = !tested.add(g.rcd);
      out.add(c);
      used.add(c);
    }
  }
  return out;
}
