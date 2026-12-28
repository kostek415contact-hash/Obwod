import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('RCD: zgubione zero i skok względem poprzedniego badania', () {
    final c = Circuit(rcdMa: 30, rcdTime: 2);
    final p = Protocol(circuits: [c]);
    expect(unusualRcd(p, c), contains('zero'));
    keepReading(p, c, Reading.rcd);
    expect(unusualRcd(p, c), isNull);
    c.rcdTime = 80;
    expect(
      unusualRcd(p, c, previous: Circuit(rcdMa: 30, rcdTime: 20)),
      contains('80'),
    );
    c.rcdTime = 25;
    expect(unusualRcd(p, c, previous: Circuit(rcdTime: 20)), isNull);
  });

  test('izolacja dużo słabsza niż w innych obwodach', () {
    Circuit point(String v) => Circuit(iso: {'L-N': v, 'L-PE': '>999'});
    final weak = point('2');
    final p = Protocol(circuits: [point('500'), point('>999'), weak]);
    expect(unusualIso(p, weak), contains('MΩ'));
    expect(unusualIso(p, p.circuits.first), isNull);
    keepReading(p, weak, Reading.insulation);
    expect(unusualIso(p, weak), isNull);
  });
}
