import 'package:obwod/modules/protocols/data/protocols.dart';

/// Dlaczego punkt nie przeszedł oceny: po jednym zdaniu na przyczynę.
List<String> explain(Protocol p, Circuit c) {
  final a = p.assessCircuit(c);
  String n(double? v) => formatNumber(v, 3);
  final time = c.rcdTime, trip = c.rcdTrip;
  return [
    if (a.loop == Verdict.fail)
      'Zs ${n(c.zs)} Ω > Za ${n(a.zsMax)} Ω ${p.networkOf(c) == 'TT' && c.hasRcd ? '(Za = 50 V / IΔn)' : '(Za = U0 / Ia = ${n(p.u0)} V / ${n(c.tripCurrent)} A${p.strict ? ', z poprawką 2/3' : ''})'}',
    if (a.insulation == Verdict.fail)
      'Izolacja poniżej ${n(minInsulation(c))} MΩ',
    if (a.loopN == Verdict.fail)
      'Ik L-N ${n(c.shortCurrentN(p.u0))} A < Ia ${n(c.tripCurrent)} A${p.strict ? ' (z poprawką 2/3)' : ''}',
    if (a.continuity == Verdict.fail) 'R PE ${n(c.pe)} Ω > ${n(p.peMax)} Ω',
    if (c.testsRcd) ...[
      if (time != null && c.selective && (time > 500 || time < 130))
        'Czas RCD ${n(time)} ms poza zakresem 130–500 ms (wyłącznik selektywny)',
      if (time != null && !c.selective && time > 300)
        'Czas RCD ${n(time)} ms > 300 ms',
      if (trip != null && (trip > c.rcdMa! || trip < c.rcdMa! / 2))
        'Prąd zadziałania ${n(trip)} mA poza zakresem ${n(c.rcdMa! / 2)}–${c.rcdMa} mA',
      if (!c.rcdButton) 'Przycisk TEST nie działa',
      if (c.touch != null && c.touch! > 50)
        'Napięcie dotykowe ${n(c.touch)} V > 50 V',
    ],
  ];
}

/// Czego brakuje do oceny punktu; puste kółko na liście ma mieć powód.
List<String> lacking(Protocol p, Circuit c) {
  final a = p.assessCircuit(c);
  final pairs = [
    for (final pair in isolationPairs(c.phases, p.networkOf(c), pen: c.pen))
      if (parseInsulation(c.iso[pair] ?? '') == null) pair,
  ];
  return [
    if (a.loop == Verdict.incomplete)
      c.zs == null ? 'brak Zs' : 'brak zabezpieczenia',
    if (a.insulation == Verdict.incomplete)
      c.iso.isEmpty ? 'brak izolacji' : 'brak izolacji ${pairs.join(', ')}',
    if (a.rcd == Verdict.incomplete) 'brak czasu RCD',
  ];
}

/// „Wypełnij w dół”: przenosi ustawienia zabezpieczenia, nigdy odczytów.
void copySettings(Circuit from, Circuit to) {
  to
    ..breaker = from.breaker
    ..maker = from.maker
    ..rcdMaker = from.rcdMaker
    ..rcdModel = from.rcdModel
    ..type = from.type
    ..amps = from.amps
    ..ia = from.ia
    ..rcdMa = from.rcdMa
    ..rcdType = from.rcdType
    ..selective = from.selective
    ..testVoltage = from.testVoltage
    ..selv = from.selv
    ..symbol = from.symbol
    ..isoShared = to.iso.isEmpty && to.riso == null
    // punkt z własnym wynikiem RCD zostaje badany
    ..rcdShared = from.hasRcd && to.rcdTime == null && to.rcdTrip == null;
}
