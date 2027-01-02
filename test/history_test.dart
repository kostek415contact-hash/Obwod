import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/keypad.dart';

void main() {
  Circuit point(String name, {String symbol = 'F1', double? zs}) =>
      Circuit(name: name, room: 'Kuchnia', symbol: symbol, amps: 16, zs: zs);

  test('stare punkty przechodzą bez odczytów i uwag', () {
    final old = Protocol(
      circuits: [
        point('Gniazdo 1', zs: .4)
          ..rcdMa = 30
          ..rcdTime = 22
          ..pe = .2
          ..note = 'luźny zacisk'
          ..iso['L-PE'] = '>999',
        point('Gniazdo 2', zs: .5)
          ..rcdMa = 30
          ..rcdShared = true
          ..isoShared = true,
      ],
    );
    final now = Protocol(circuits: [point('Lampa')]);
    final added = copyPoints(old, now, {'Kuchnia'});
    expect([for (final c in added) c.name], ['Gniazdo 1', 'Gniazdo 2']);
    for (final c in added) {
      expect([c.zs, c.rcdTime, c.pe], [null, null, null]);
      expect(c.iso, isEmpty);
      expect(c.note, '');
    }
    expect([added.first.testsRcd, added.last.testsRcd], [true, false]);
    expect([added.first.isoShared, added.last.isoShared], [false, true]);
    // F1 jest już zajęte: cały stary obwód dostaje nowy numer
    expect({for (final c in added) c.symbol}, {'F2'});
    now.circuits.addAll(added);
    expect(copyPoints(old, now, {'Kuchnia'}), isEmpty);
    expect(copyPoints(old, Protocol(), {'Salon'}), isEmpty);
  });

  test('nietypowy Zs: sąsiedzi, przecinek, poprzednie badanie', () {
    final p = Protocol(
      circuits: [point('1', zs: .43), point('2', zs: .5), point('3', zs: 1.9)],
    );
    expect(unusualZs(p, p.circuits[2]), contains('pobliskich'));
    expect(unusualZs(p, p.circuits[0]), isNull);
    expect(unusualZs(p, point('4', zs: 43)), contains('przecinek'));
    final alone = point('5', symbol: 'F9', zs: 1.2);
    expect(unusualZs(p, alone), isNull);
    expect(unusualZs(p, alone, previous: .4), contains('Poprzednio'));
    expect(unusualZs(p, alone, previous: 1), isNull);
  });

  test('potwierdzony odczyt nie ostrzega, aż się zmieni', () {
    final p = Protocol(
      circuits: [point('1', zs: .4), point('2', zs: .5), point('3', zs: 1.9)],
    );
    final c = p.circuits[2];
    keepReading(p, c);
    expect(unusualZs(p, c), isNull);
    c.zs = 2.4;
    expect(unusualZs(p, c), isNotNull);
  });

  test('lista punktów: bez odczytów i bez formuł dla arkusza', () {
    final p = Protocol(circuits: [point('=2+3; x', zs: .77)]);
    final lines = pointList(p).split('\r\n');
    expect(lines, hasLength(2));
    expect(lines.last, contains('"\'=2+3; x"'));
    expect(lines.last, contains('B16'));
    expect(lines.last, isNot(contains('0,77')));
  });

  test('klawisze nie tworzą błędnych liczb', () {
    expect(typed('', ','), '0,');
    expect(typed('>', ','), '>0,');
    expect(typed('1,5', ','), '1,5');
    expect(typed('12', '⌫'), '1');
    expect(typed('', '⌫'), '');
  });
}
