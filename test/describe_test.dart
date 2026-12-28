import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/advice.dart';
import 'package:obwod/modules/protocols/data/describe.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

List<String> read(String text) => [
  for (final g in describe(text).groups) g.summary,
];

void main() {
  test('pokoje, liczby, zabezpieczenia i jeden RCD dla wszystkich', () {
    expect(
      read(
        'Parter, kuchnia: 4 gniazda B16, płyta 3 fazy. '
        'Salon dwie lampy. RCD 30 mA typ A.',
      ),
      [
        'Parter / Kuchnia · 4 × Gniazdo · B16 · RCD 30 mA typ A',
        'Parter / Kuchnia · 1 × Płyta · B16 3-fazowy · RCD 30 mA typ A',
        'Parter / Salon · 2 × Oświetlenie · B10 · RCD 30 mA typ A',
      ],
    );
  });

  test('mowa potoczna, odmiany, literówki i miejsce po urządzeniu', () {
    expect(read('cztery gniazdka w kuchni i 2 gniazda w łazience'), [
      'Kuchnia · 4 × Gniazdo · B16',
      'Łazienka · 2 × Gniazdo · B16',
    ]);
    expect(read('na 1 piętrze pokój dziecka gniazda 3 c16'), [
      '1 piętro / Pokój dziecka · 3 × Gniazdo · C16',
    ]);
    expect(read('garaż gnaizda x2, brama garażowa, gniazdo siłowe'), [
      'Garaż · 2 × Gniazdo · B16',
      'Garaż · 1 × Brama · B16',
      'Garaż · 1 × Gniazdo siłowe · B16 3-fazowy',
    ]);
    expect(read('pokój 2, pięć lamp'), ['Pokój 2 · 5 × Oświetlenie · B10']);
  });

  test('zabezpieczenie przed urządzeniem i po nim', () {
    expect(read('4 gniazda, B10 oświetlenie'), [
      '4 × Gniazdo · B16',
      '1 × Oświetlenie · B10',
    ]);
    final g = describe('gniazda B20 lampy').groups;
    expect(g.map((g) => g.assumed), [false, true]);
    expect(g.first.amps, 20);
  });

  test('„3 fazy” trafia do właściwego urządzenia', () {
    expect(read('płyta 3 fazy B16, salon 2 lampy'), [
      '1 × Płyta · B16 3-fazowy',
      'Salon · 2 × Oświetlenie · B10',
    ]);
    expect(read('2 lampy, 3 fazowe gniazdo'), [
      '2 × Oświetlenie · B10',
      '1 × Gniazdo · B16 3-fazowy',
    ]);
  });

  test('bez rcd, dwa różne wyłączniki i nieznane słowa', () {
    final r = describe(
      'gniazda rcd 30 mA, lampy bez rcd. łazienka gniazdo rcd 10 mA typ A, '
      'fontanna',
    );
    expect(r.groups.map((g) => g.rcdMa), [30, null, 10]);
    expect(r.unknown, ['fontanna']);
  });

  test('punkty: izolacja raz na obwód, RCD raz, bez odczytów', () {
    final p = Protocol();
    final points = buildPoints(
      describe('kuchnia 3 gniazda, płyta. rcd 30 mA').groups,
      p,
    );
    expect(points.map((c) => c.name), [
      'Gniazdo 1',
      'Gniazdo 2',
      'Gniazdo 3',
      'Płyta',
    ]);
    expect(points.map((c) => c.symbol), ['F1', 'F1', 'F1', 'F2']);
    expect(points.map((c) => c.isoShared), [false, true, true, false]);
    expect(points.map((c) => c.rcdShared), [false, true, true, true]);
    expect(points.every((c) => c.zs == null && c.riso == null), isTrue);
  });

  test('zalecenia zbierają punkty z tym samym błędem', () {
    final p = Protocol(
      circuits: [
        Circuit(amps: 16, zs: 9),
        Circuit(amps: 16, zs: 0.5),
        Circuit(amps: 16, zs: 8),
      ],
    );
    expect(advice(p).single, startsWith('Punkty 1, 3: sprawdzić'));
  });
}
