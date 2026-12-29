import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  Circuit point(double? zn) =>
      Circuit(type: 'B', amps: 16, zs: 0.8, zn: zn, rcdMa: null);
  Assessment judge(Circuit c, {bool strict = false}) =>
      assess(c, network: 'TN-S', u0: 230, strict: strict);

  test('pętla L-N: ocena po prądzie zwarciowym', () {
    // B16: Ia = 80 A, więc Z najwyżej 2,875 Ω
    expect(judge(point(null)).loopN, isNull);
    expect(judge(point(2.8)).loopN, Verdict.ok);
    expect(judge(point(3.0)).loopN, Verdict.fail);
    expect(judge(point(3.0)).verdict, Verdict.fail);
    expect(judge(point(2.0), strict: true).loopN, Verdict.fail);
    expect(point(2.3).shortCurrentN(230), closeTo(100, 0.001));
  });

  test('pętla L-N zapisuje się i wraca', () {
    expect(Circuit.fromJson(point(0.95).toJson()).zn, 0.95);
    expect(point(null).toJson(), isNot(contains('zn')));
    expect(point(0.95).blankCopy().zn, isNull);
  });
}
