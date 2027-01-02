import 'package:obwod/modules/protocols/data/protocols.dart';

/// Badanie, które przechodzi szybkie wpisywanie.
enum Test {
  loop('Pętla zwarcia'),
  rcd('RCD'),
  insulation('Izolacja'),
  continuity('Ciągłość');

  const Test(this.label);
  final String label;

  /// null, gdy badanie nie dotyczy punktu (brak RCD).
  Verdict? verdict(Protocol p, Circuit c) {
    final a = p.assessCircuit(c);
    return switch (this) {
      Test.loop => c.noLoop && c.zs == null ? null : a.loop,
      Test.rcd => a.rcd,
      Test.insulation => a.insulation,
      Test.continuity =>
        c.pe == null ? Verdict.incomplete : a.continuity ?? Verdict.ok,
    };
  }
}
