import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/copy.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

void main() {
  Circuit device() => Circuit(
    id: 'd',
    name: 'Pomiar 1/1 (RCD)',
    rcdMa: 30,
    rcdType: 'A',
    rcdTime: 19,
    noLoop: true,
    isoShared: true,
  );
  Circuit point(String id) => Circuit(
    id: id,
    name: 'Gniazdo $id',
    symbol: 'F1',
    amps: 16,
    zs: 0.5,
    rcdMa: 30,
    rcdType: 'A',
    rcdShared: true,
    rcdFrom: 'd',
    isoShared: id != '1',
    iso: id == '1' ? {'L-PE': '>999'} : null,
  );

  test(
    'powielony obwód: nowe oznaczenie, ta sama różnicówka, bez odczytów',
    () {
      final all = [device(), point('1'), point('2')];
      final made = copyBreaker(all, all[1]);
      expect(made.map((c) => (c.name, c.symbol, c.zs, c.iso.length)), [
        ('Gniazdo 3', 'F2', null, 0),
        ('Gniazdo 4', 'F2', null, 0),
      ]);
      expect(made.map((c) => c.isoShared), [false, true]);
      expect(made.map((c) => rcdSource([...all, ...made], c)?.id), ['d', 'd']);
      expect(pointsOf([...all, ...made], made.first), hasLength(2));
    },
  );

  test('powielona różnicówka bierze ze sobą swoje obwody', () {
    final all = [device(), point('1'), point('2')];
    final made = copyDevice(all, all.first);
    final copy = made.first;
    expect((rcdOnly(copy), copy.rcdTime, copy.name), (true, null, ''));
    expect(made.skip(1).map((c) => c.rcdFrom).toSet(), {copy.id});
    expect(made.skip(1).map((c) => c.symbol).toSet(), {'F2'});
    // oryginały zostają przy swojej
    expect(all.skip(1).map((c) => c.rcdFrom).toSet(), {'d'});
  });
}
