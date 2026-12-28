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
    Verdict? check({required bool selv}) => Protocol(network: 'TN-S')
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

  test('jeden RCD bada się raz, choć chroni kilka punktów', () {
    final first = Circuit(amps: 16, rcdMa: 30, rcdTime: 20);
    final next = first.blankCopy();
    expect((first.testsRcd, next.hasRcd, next.testsRcd), (true, true, false));
    expect(Circuit.fromJson(next.toJson()).rcdShared, isTrue);
    final a = assess(next..zs = .5, network: 'TN-S', u0: 230);
    expect(a.rcd, isNull);
  });

  test('izolacja raz na obwód; brak pomiaru nie daje oceny pozytywnej', () {
    final first = Circuit(amps: 16, zs: .5, iso: {'L-N': '>999'});
    final next = first.blankCopy()..zs = .6;
    expect(assess(next, network: 'TN-S', u0: 230).insulation, isNull);
    expect(assess(next, network: 'TN-S', u0: 230).verdict, Verdict.ok);
    expect(missingShared([first, next]), isEmpty);
    expect(missingShared([next]).single, contains('izolacji obwodu B16'));
    expect(Protocol(circuits: [next]).verdict, Verdict.incomplete);

    handOver([first, next], first);
    expect(next.isoShared, isFalse);
  });

  test('kolejna nazwa i prąd zwarciowy liczą się same', () {
    final list = [Circuit(name: 'Gniazdo 4'), Circuit(name: 'Płyta')];
    expect(followingName(list, 'Gniazdo 4'), 'Gniazdo 5');
    expect(followingName(list, 'Płyta'), '');
    expect(Circuit(zs: .5).shortCurrent(230), 460);
    expect(Circuit().shortCurrent(230), isNull);
  });
}
