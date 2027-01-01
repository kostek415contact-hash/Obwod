import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/circuit.dart';

class Assessment {
  Assessment(
    this.loop,
    this.insulation,
    this.rcd,
    this.problems, {
    this.continuity,
    this.loopN,
    this.zsMax,
  });
  final Verdict loop;

  /// null, gdy izolację obwodu mierzy się w innym punkcie.
  final Verdict? insulation;

  /// null, gdy w punkcie nie bada się RCD.
  final Verdict? rcd;
  final List<String> problems;

  /// null bez odczytu albo bez przyjętej wartości dopuszczalnej.
  final Verdict? continuity;
  final double? zsMax;

  /// Ochrona przed prądem zwarciowym L-N; null bez pomiaru.
  final Verdict? loopN;

  Verdict get verdict =>
      combine([loop, ?loopN, ?insulation, ?rcd, ?continuity]);
}

Verdict combine(Iterable<Verdict> all) {
  if (all.contains(Verdict.fail)) return Verdict.fail;
  if (all.isEmpty || all.contains(Verdict.incomplete)) {
    return Verdict.incomplete;
  }
  return Verdict.ok;
}

/// Najmniejsza dopuszczalna rezystancja izolacji (PN-HD 60364-6).
/// 0,5 MΩ dotyczy tylko SELV i PELV. Obwód 230 V mierzony napięciem 250 V
/// (np. przy ogranicznikach przepięć) nadal wymaga 1 MΩ.
double minInsulation(Circuit c) => c.selv && c.testVoltage <= 250 ? 0.5 : 1.0;

/// Ocena obwodu. [strict] to poprawka 2/3 na nagrzanie przewodów.
Assessment assess(
  Circuit c, {
  required String network,
  required double u0,
  bool strict = false,
  double? peMax,
}) {
  final problems = <String>[];

  double? zsMax;
  if (network == 'TT' && c.hasRcd) {
    zsMax = 50 / (c.rcdMa! / 1000); // napięcie dotykowe najwyżej 50 V
  } else if (network == 'TT' && isFuse(c.type)) {
    // w TT bez RCD czas to 0,2 s, a tablica go nie obejmuje
  } else if (c.tripCurrent != null && c.tripCurrent! > 0) {
    zsMax = u0 / c.tripCurrent! * (strict ? 2 / 3 : 1);
  }
  var loop = Verdict.ok;
  if (c.noLoop && c.zs == null) {
    // nic do oceny
  } else if (c.zs == null || zsMax == null) {
    loop = Verdict.incomplete;
  } else if (c.zs! > zsMax) {
    loop = Verdict.fail;
    problems.add('Zs za duża');
  }

  // Ik = U0 / Z musi osiągnąć prąd wyłączający zabezpieczenia; w TT też,
  // bo zwarcie L-N nie płynie przez ziemię
  Verdict? loopN;
  if (c.zn != null) {
    final ia = c.tripCurrent;
    if (ia == null || ia <= 0) {
      loopN = Verdict.incomplete;
    } else if (c.zn! > u0 / ia * (strict ? 2 / 3 : 1)) {
      loopN = Verdict.fail;
      problems.add('za mały prąd zwarciowy L-N');
    } else {
      loopN = Verdict.ok;
    }
  }

  final pairs = isolationPairs(c.phases, network, pen: c.pen);
  final values = [for (final p in pairs) parseInsulation(c.iso[p] ?? '')];
  final entered = [...values.nonNulls, if (c.iso.isEmpty) ?c.riso];
  Verdict? insulation = Verdict.ok;
  // wiersz z samym badaniem RCD nie jest obwodem do pomiaru izolacji
  if (c.isoShared || (rcdOnly(c) && c.iso.isEmpty && c.riso == null)) {
    insulation = null;
  } else if (entered.any((v) => v < minInsulation(c))) {
    insulation = Verdict.fail;
    problems.add('izolacja za słaba');
  } else if (entered.isEmpty || (c.iso.isNotEmpty && values.contains(null))) {
    insulation = Verdict.incomplete;
  }

  Verdict? rcd;
  if (c.testsRcd) {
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

  Verdict? continuity;
  if (c.pe != null && peMax != null) {
    continuity = c.pe! <= peMax ? Verdict.ok : Verdict.fail;
    if (continuity == Verdict.fail) {
      problems.add('za duża rezystancja przewodu ochronnego');
    }
  }

  return Assessment(
    loop,
    insulation,
    rcd,
    problems,
    continuity: continuity,
    loopN: loopN,
    zsMax: zsMax,
  );
}
