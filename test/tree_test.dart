import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('drzewo: piętra i pomieszczenia w kolejności pojawienia się', () {
    final p = Protocol(
      circuits: [
        Circuit(name: 'a', floor: 'Parter', room: 'Kuchnia'),
        Circuit(name: 'b', floor: 'Piętro', room: 'Pokój'),
        Circuit(name: 'c', floor: 'Parter', room: 'Salon'),
        Circuit(name: 'd', floor: 'Parter', room: 'Kuchnia'),
      ],
    );
    expect(p.ordered.map((c) => c.name).join(), 'adcb');
    expect(nextNumber([Circuit(name: 'Gniazdo 4')], 'Gniazdo'), 5);
  });

  test('kopia punktu nie przenosi wyników', () {
    final c = Circuit(
      name: 'x',
      floor: 'Parter',
      amps: 16,
      zs: 0.5,
      rcdMa: 30,
      rcdTime: 20,
      pe: 0.1,
      iso: {'L-PE': '500'},
    ).blankCopy();
    expect([c.zs, c.rcdTime, c.pe], [null, null, null]);
    expect(c.iso, isEmpty);
    expect((c.floor, c.amps, c.rcdMa), ('Parter', 16, 30));
  });

  test('0,5 MΩ tylko dla SELV i PELV', () {
    Verdict check({required bool selv}) => Protocol(network: 'TN-S')
        .assessCircuit(
          Circuit(
            selv: selv,
            testVoltage: 250,
            iso: {'L-N': '0,7', 'L-PE': '0,7', 'N-PE': '0,7'},
          ),
        )
        .insulation;
    expect(check(selv: false), Verdict.fail);
    expect(check(selv: true), Verdict.ok);
  });

  test('puste nowe pola nie zmieniają zapisu starych protokołów', () {
    final json = Circuit(name: 'x').toJson();
    expect(json.containsKey('floor') || json.containsKey('selv'), isFalse);
  });
}
