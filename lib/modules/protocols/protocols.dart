import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../core/database.dart';
import 'signature.dart';

/// Wartość wpisana z klawiatury: przecinek lub kropka, puste = brak.
double? parseNumber(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v == null || !v.isFinite || v < 0 ? null : v;
}

String formatNumber(double? v, [int digits = 2]) {
  if (v == null) return '';
  var s = v.toStringAsFixed(digits);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s.replaceAll('.', ',');
}

/// Krotność prądu znamionowego dająca zadziałanie wyzwalacza zwarciowego.
const tripFactors = {'B': 5, 'C': 10, 'D': 20};
const networks = ['TN-S', 'TN-C-S', 'TN-C', 'TT'];

enum Verdict {
  ok('pozytywna'),
  fail('negatywna'),
  incomplete('niepełne dane');

  const Verdict(this.label);
  final String label;
}

/// Pary żył do pomiaru izolacji. W TN-C przewód N i PE to jeden PEN.
List<String> isolationPairs(int phases, String network, {bool pen = false}) {
  final lines = phases == 3 ? ['L1', 'L2', 'L3'] : ['L'];
  if (network == 'TN-C') pen = true;
  return [
    if (phases == 3) ...['L1-L2', 'L1-L3', 'L2-L3'],
    for (final l in lines) '$l-${pen ? 'PEN' : 'N'}',
    if (!pen) ...[for (final l in lines) '$l-PE', 'N-PE'],
  ];
}

/// Wynik izolacji bywa wpisany jako „>999”.
double? parseInsulation(String text) =>
    parseNumber(text.trim().replaceFirst(RegExp(r'^>\s*'), ''));

class Circuit {
  Circuit({
    String? id,
    this.name = '',
    this.breaker = '',
    this.symbol = '',
    this.room = '',
    this.type = 'B',
    this.amps,
    this.ia,
    this.zs,
    this.phases = 1,
    this.testVoltage = 500,
    this.riso,
    Map<String, String>? iso,
    this.rcdMa,
    this.rcdType = 'AC',
    this.rcdButton = true,
    this.selective = false,
    this.pen = false,
    this.rcdTime,
    this.rcdTrip,
    this.touch,
    this.pe,
    this.note = '',
  }) : id = id ?? newId(),
       iso = iso ?? {};

  /// Stały znak obwodu, potrzebny do łączenia zmian z dwóch urządzeń.
  final String id;

  String name, breaker, symbol, room, type, rcdType, note;

  /// Prąd znamionowy zabezpieczenia i ręcznie podany prąd wyłączający (inne).
  /// [riso] to jedna wartość izolacji z protokołów sprzed wersji 0.6.
  double? amps, ia, zs, riso, rcdTime, rcdTrip, touch, pe;
  int phases, testVoltage;
  final Map<String, String> iso;
  int? rcdMa;
  bool selective, rcdButton;

  /// Stara instalacja: wspólny przewód PEN zamiast osobnych N i PE.
  bool pen;

  bool get hasRcd => rcdMa != null;

  double? get tripCurrent {
    final factor = tripFactors[type];
    if (factor == null) return ia;
    return amps == null ? null : amps! * factor;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'breaker': breaker,
    'symbol': symbol,
    'room': room,
    'type': type,
    'amps': amps,
    'ia': ia,
    'zs': zs,
    'phases': phases,
    'testVoltage': testVoltage,
    'riso': riso,
    'iso': Map.of(iso),
    'rcdMa': rcdMa,
    'rcdType': rcdType,
    'rcdButton': rcdButton,
    'selective': selective,
    'pen': pen,
    'rcdTime': rcdTime,
    'rcdTrip': rcdTrip,
    'touch': touch,
    'pe': pe,
    'note': note,
  };

  static Circuit fromJson(Map<String, dynamic> j, [String? oldId]) {
    double? n(String k) => (j[k] as num?)?.toDouble();
    String s(String k, [String or = '']) => j[k] as String? ?? or;
    return Circuit(
      id: j['id'] as String? ?? oldId,
      name: s('name'),
      breaker: s('breaker'),
      symbol: s('symbol'),
      room: s('room'),
      type: s('type', 'B'),
      amps: n('amps'),
      ia: n('ia'),
      zs: n('zs'),
      phases: (j['phases'] as num?)?.toInt() ?? 1,
      testVoltage: (j['testVoltage'] as num?)?.toInt() ?? 500,
      riso: n('riso'),
      iso: (j['iso'] as Map<String, dynamic>?)?.cast<String, String>(),
      rcdMa: (j['rcdMa'] as num?)?.toInt(),
      rcdType: s('rcdType', 'AC'),
      rcdButton: j['rcdButton'] as bool? ?? true,
      selective: j['selective'] as bool? ?? false,
      pen: j['pen'] as bool? ?? false,
      rcdTime: n('rcdTime'),
      rcdTrip: n('rcdTrip'),
      touch: n('touch'),
      pe: n('pe'),
      note: s('note'),
    );
  }
}

class Assessment {
  Assessment(this.loop, this.insulation, this.rcd, this.problems, {this.zsMax});
  final Verdict loop, insulation;

  /// null, gdy obwód nie ma RCD.
  final Verdict? rcd;
  final List<String> problems;
  final double? zsMax;

  Verdict get verdict => combine([loop, insulation, ?rcd]);
}

Verdict combine(Iterable<Verdict> all) {
  if (all.contains(Verdict.fail)) return Verdict.fail;
  if (all.isEmpty || all.contains(Verdict.incomplete)) {
    return Verdict.incomplete;
  }
  return Verdict.ok;
}

/// Najmniejsza dopuszczalna rezystancja izolacji (PN-HD 60364-6).
double minInsulation(int testVoltage) => testVoltage <= 250 ? 0.5 : 1.0;

/// Ocena obwodu. [strict] to poprawka 2/3 na nagrzanie przewodów.
Assessment assess(
  Circuit c, {
  required String network,
  required double u0,
  bool strict = false,
}) {
  final problems = <String>[];

  double? zsMax;
  if (network == 'TT' && c.hasRcd) {
    zsMax = 50 / (c.rcdMa! / 1000); // napięcie dotykowe najwyżej 50 V
  } else if (c.tripCurrent != null && c.tripCurrent! > 0) {
    zsMax = u0 / c.tripCurrent! * (strict ? 2 / 3 : 1);
  }
  var loop = Verdict.ok;
  if (c.zs == null || zsMax == null) {
    loop = Verdict.incomplete;
  } else if (c.zs! > zsMax) {
    loop = Verdict.fail;
    problems.add('Zs za duża');
  }

  final pairs = isolationPairs(c.phases, network, pen: c.pen);
  final values = [for (final p in pairs) parseInsulation(c.iso[p] ?? '')];
  final entered = [...values.nonNulls, if (c.iso.isEmpty) ?c.riso];
  var insulation = Verdict.ok;
  if (entered.any((v) => v < minInsulation(c.testVoltage))) {
    insulation = Verdict.fail;
    problems.add('izolacja za słaba');
  } else if (entered.isEmpty || (c.iso.isNotEmpty && values.contains(null))) {
    insulation = Verdict.incomplete;
  }

  Verdict? rcd;
  if (c.hasRcd) {
    final found = problems.length;
    final time = c.rcdTime;
    if (time != null &&
        (time > (c.selective ? 500 : 300) || (c.selective && time < 130))) {
      problems.add('zły czas RCD');
    }
    final trip = c.rcdTrip;
    if (trip != null && (trip > c.rcdMa! || trip < c.rcdMa! / 2)) {
      problems.add('zły prąd RCD');
    }
    if (!c.rcdButton) problems.add('przycisk TEST nie działa');
    if (c.touch != null && c.touch! > 50) {
      problems.add('napięcie dotykowe ponad 50 V');
    }
    rcd = problems.length > found
        ? Verdict.fail
        : time == null
        ? Verdict.incomplete
        : Verdict.ok;
  }

  return Assessment(loop, insulation, rcd, problems, zsMax: zsMax);
}

const testKinds = ['okresowe', 'odbiorcze'];

const installations = ['nowa', 'rozbudowa', 'modyfikacja', 'istniejąca'];

/// Domyślny wykaz; w protokole można go zmienić.
const defaultNorms =
    'Ustawa z dnia 7 lipca 1994 r. Prawo budowlane\n'
    'Ustawa z dnia 10 kwietnia 1997 r. Prawo energetyczne\n'
    'Rozporządzenie MFiG z dnia 20 listopada 2026 r. w sprawie warunków technicznych budynków (Dz.U. 2026 poz. 1579)\n'
    'Rozporządzenie Ministra Energii z dnia 28 sierpnia 2019 r. w sprawie bezpieczeństwa i higieny pracy przy urządzeniach energetycznych\n'
    'Rozporządzenie Ministra Klimatu i Środowiska z dnia 1 lipca 2022 r. w sprawie stwierdzania posiadania kwalifikacji\n'
    'PN-HD 60364-6:2016-07 Instalacje elektryczne niskiego napięcia. Sprawdzanie\n'
    'PN-HD 60364-4-41:2017-09 Ochrona przed porażeniem elektrycznym\n'
    'PN-HD 60364-5-54 Układy uziemiające i przewody ochronne\n'
    'PN-EN 61557 Przyrządy do sprawdzania środków ochrony\n'
    'PN-EN 60898-1 Wyłączniki nadprądowe\n'
    'PN-EN 61008-1, PN-EN 61009-1 Wyłączniki różnicowoprądowe';

/// Wykaz domyślny z wersji 0.6; nie przenosimy go do nowych protokołów.
const previousDefaultNorms =
    'PN-HD 60364-6:2016-07 Instalacje elektryczne niskiego napięcia. Sprawdzanie\n'
    'PN-HD 60364-4-41:2017-09 Ochrona przed porażeniem elektrycznym\n'
    'PN-HD 60364-5-54 Układy uziemiające i przewody ochronne\n'
    'PN-EN 61557 Przyrządy do sprawdzania środków ochrony\n'
    'PN-EN 60898-1 Wyłączniki nadprądowe\n'
    'PN-EN 61008-1, PN-EN 61009-1 Wyłączniki różnicowoprądowe';

/// Pola tekstowe protokołu trzymane pod własnymi nazwami.
const protocolTexts = [
  'inspectorCert',
  'supervisorCert',
  'meterSerial',
  'works',
  'limitations',
  'deviations',
];

class Protocol {
  Protocol({
    String? id,
    this.clientId,
    this.title = '',
    int? createdAt,
    this.number = '',
    this.testKind = 'okresowe',
    this.nextDate = '',
    this.conditions = '',
    this.place = '',
    this.network = 'TN-C-S',
    this.u0 = 230,
    this.strict = false,
    this.inspector = '',
    this.supervisor = '',
    this.meter = '',
    this.norms = defaultNorms,
    this.notes = '',
    this.installation = 'istniejąca',
    this.signature = '',
    Map<String, String>? extra,
    List<Circuit>? circuits,
  }) : id = id ?? newId(),
       extra = extra ?? {},
       createdAt = createdAt ?? now(),
       circuits = circuits ?? [];

  final String id;
  String? clientId;
  String title, place, network, inspector, supervisor, meter, notes, norms;
  String number, testKind, nextDate, conditions, installation;

  /// Zakodowany podpis klienta, pusty gdy nie ma.
  String signature;

  /// Odcisk tego, co klient podpisuje.
  String get fingerprint => Signature.fingerprint({
    'client': clientId,
    'title': title,
    'number': number,
    'place': place,
    'testKind': testKind,
    'network': network,
    'u0': u0,
    'strict': strict,
    'notes': notes,
    'nextDate': nextDate,
    'circuits': [for (final c in circuits) c.toJson()],
  });

  /// Podpis, o ile protokół nie zmienił się od jego złożenia.
  Signature? get signed {
    final s = Signature.decode(signature);
    return s?.print == fingerprint ? s : null;
  }

  /// Wartości pól z [protocolTexts].
  final Map<String, String> extra;
  String text(String key) => extra[key] ?? '';
  int createdAt;
  double u0;
  bool strict;
  final List<Circuit> circuits;

  Assessment assessCircuit(Circuit c) =>
      assess(c, network: network, u0: u0, strict: strict);

  Verdict get verdict => combine(circuits.map((c) => assessCircuit(c).verdict));
}

class ProtocolRepo {
  ProtocolRepo(this.db);
  final Database db;

  Protocol _from(Row r) {
    final d = jsonDecode(r['data'] as String) as Map<String, dynamic>;
    String s(String k) => d[k] as String? ?? '';
    return Protocol(
      id: r['id'] as String,
      clientId: r['client_id'] as String?,
      title: r['title'] as String,
      createdAt: r['created_at'] as int,
      number: s('number'),
      testKind: d['testKind'] as String? ?? 'okresowe',
      nextDate: s('nextDate'),
      conditions: s('conditions'),
      supervisor: s('supervisor'),
      norms: d['norms'] as String? ?? defaultNorms,
      installation: d['installation'] as String? ?? 'istniejąca',
      signature: s('signature'),
      extra: {for (final k in protocolTexts) k: s(k)},
      place: s('place'),
      network: s('network'),
      u0: (d['u0'] as num?)?.toDouble() ?? 230,
      strict: d['strict'] as bool? ?? false,
      inspector: s('inspector'),
      meter: s('meter'),
      notes: s('notes'),
      circuits: [
        // starsze obwody bez znaku dostają numer: ten sam na każdym urządzeniu
        for (final (i, c) in (d['circuits'] as List? ?? []).indexed)
          Circuit.fromJson(c as Map<String, dynamic>, 'i$i'),
      ],
    );
  }

  List<Protocol> all() => db
      .select(
        'SELECT * FROM protocols WHERE deleted=0 ORDER BY created_at DESC',
      )
      .map(_from)
      .toList();

  void save(Protocol p) => db.execute(
    'INSERT OR REPLACE INTO protocols(id,client_id,title,created_at,data,updated_at,deleted) '
    'VALUES(?,?,?,?,?,?,0)',
    [
      p.id,
      p.clientId,
      p.title,
      p.createdAt,
      jsonEncode({
        'number': p.number,
        'testKind': p.testKind,
        'nextDate': p.nextDate,
        'conditions': p.conditions,
        'supervisor': p.supervisor,
        'norms': p.norms,
        'installation': p.installation,
        if (p.signature.isNotEmpty) 'signature': p.signature,
        for (final k in protocolTexts) k: p.text(k),
        'place': p.place,
        'network': p.network,
        'u0': p.u0,
        'strict': p.strict,
        'inspector': p.inspector,
        'meter': p.meter,
        'notes': p.notes,
        'circuits': [for (final c in p.circuits) c.toJson()],
      }),
      now(),
    ],
  );

  void delete(String id) => db.execute(
    'UPDATE protocols SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
