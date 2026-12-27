import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../core/database.dart';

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

class Circuit {
  Circuit({
    this.name = '',
    this.type = 'B',
    this.amps,
    this.ia,
    this.zs,
    this.testVoltage = 500,
    this.riso,
    this.rcdMa,
    this.selective = false,
    this.rcdTime,
    this.rcdTrip,
    this.pe,
    this.note = '',
  });

  String name, type, note;

  /// Prąd znamionowy zabezpieczenia i ręcznie podany prąd wyłączający (inne).
  double? amps, ia, zs, riso, rcdTime, rcdTrip, pe;
  int testVoltage;
  int? rcdMa;
  bool selective;

  bool get hasRcd => rcdMa != null;

  double? get tripCurrent {
    final factor = tripFactors[type];
    if (factor == null) return ia;
    return amps == null ? null : amps! * factor;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'type': type,
    'amps': amps,
    'ia': ia,
    'zs': zs,
    'testVoltage': testVoltage,
    'riso': riso,
    'rcdMa': rcdMa,
    'selective': selective,
    'rcdTime': rcdTime,
    'rcdTrip': rcdTrip,
    'pe': pe,
    'note': note,
  };

  static Circuit fromJson(Map<String, dynamic> j) {
    double? n(String k) => (j[k] as num?)?.toDouble();
    return Circuit(
      name: j['name'] as String? ?? '',
      type: j['type'] as String? ?? 'B',
      amps: n('amps'),
      ia: n('ia'),
      zs: n('zs'),
      testVoltage: (j['testVoltage'] as num?)?.toInt() ?? 500,
      riso: n('riso'),
      rcdMa: (j['rcdMa'] as num?)?.toInt(),
      selective: j['selective'] as bool? ?? false,
      rcdTime: n('rcdTime'),
      rcdTrip: n('rcdTrip'),
      pe: n('pe'),
      note: j['note'] as String? ?? '',
    );
  }
}

class Assessment {
  Assessment(this.verdict, this.problems, {this.zsMax});
  final Verdict verdict;
  final List<String> problems;
  final double? zsMax;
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
  var missing = false;

  double? zsMax;
  if (network == 'TT' && c.hasRcd) {
    zsMax = 50 / (c.rcdMa! / 1000); // napięcie dotykowe najwyżej 50 V
  } else if (c.tripCurrent != null && c.tripCurrent! > 0) {
    zsMax = u0 / c.tripCurrent! * (strict ? 2 / 3 : 1);
  }
  if (c.zs == null || zsMax == null) {
    missing = true;
  } else if (c.zs! > zsMax) {
    problems.add('Zs za duża');
  }

  if (c.riso == null) {
    missing = true;
  } else if (c.riso! < minInsulation(c.testVoltage)) {
    problems.add('izolacja za słaba');
  }

  if (c.hasRcd) {
    final time = c.rcdTime;
    if (time == null) {
      missing = true;
    } else if (time > (c.selective ? 500 : 300) ||
        (c.selective && time < 130)) {
      problems.add('zły czas RCD');
    }
    final trip = c.rcdTrip;
    if (trip != null && (trip > c.rcdMa! || trip < c.rcdMa! / 2)) {
      problems.add('zły prąd RCD');
    }
  }

  return Assessment(
    problems.isNotEmpty
        ? Verdict.fail
        : missing
        ? Verdict.incomplete
        : Verdict.ok,
    problems,
    zsMax: zsMax,
  );
}

class Protocol {
  Protocol({
    String? id,
    this.clientId,
    this.title = '',
    int? createdAt,
    this.place = '',
    this.network = 'TN-C-S',
    this.u0 = 230,
    this.strict = false,
    this.inspector = '',
    this.meter = '',
    this.notes = '',
    List<Circuit>? circuits,
  }) : id = id ?? newId(),
       createdAt = createdAt ?? now(),
       circuits = circuits ?? [];

  final String id;
  String? clientId;
  String title, place, network, inspector, meter, notes;
  int createdAt;
  double u0;
  bool strict;
  final List<Circuit> circuits;

  Assessment assessCircuit(Circuit c) =>
      assess(c, network: network, u0: u0, strict: strict);

  Verdict get verdict {
    final all = circuits.map((c) => assessCircuit(c).verdict).toSet();
    if (all.contains(Verdict.fail)) return Verdict.fail;
    if (all.isEmpty || all.contains(Verdict.incomplete)) {
      return Verdict.incomplete;
    }
    return Verdict.ok;
  }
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
      place: s('place'),
      network: s('network'),
      u0: (d['u0'] as num?)?.toDouble() ?? 230,
      strict: d['strict'] as bool? ?? false,
      inspector: s('inspector'),
      meter: s('meter'),
      notes: s('notes'),
      circuits: [
        for (final c in d['circuits'] as List? ?? [])
          Circuit.fromJson(c as Map<String, dynamic>),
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
