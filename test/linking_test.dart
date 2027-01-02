import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/linking.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

void main() {
  Circuit iso(String cell) => Circuit(
    id: 'i$cell',
    name: 'Izolacja $cell',
    noLoop: true,
    iso: {'L-PE': '>999'},
  );
  Circuit point(String cell) => Circuit(
    id: 'p$cell',
    name: 'Pomiar $cell',
    zs: 0.6,
    amps: 16,
    maker: 'ABC',
    isoShared: true,
    rcdMa: 30,
    rcdType: 'A',
    rcdShared: true,
    rcdFrom: 'd',
  );
  Circuit device() =>
      Circuit(id: 'd', rcdMa: 30, rcdType: 'A', rcdTime: 20, noLoop: true);

  test('pary po numerach i po kolei', () {
    final all = [device(), iso('2/1'), iso('2/2'), point('2/2'), point('3/1')];
    final u = unlinked(all);
    expect(u.isolations.map((c) => c.id), ['i2/1', 'i2/2']);
    expect(u.points.map((c) => c.id), ['p2/2', 'p3/1']);
    expect(suggestLinks(u, byNumber: true), {'i2/2': 'p2/2'});
    expect(suggestLinks(u, byNumber: false), {'i2/1': 'p2/2', 'i2/2': 'p3/1'});
  });

  test('połączony punkt zachowuje zabezpieczenie i różnicówkę', () {
    final all = [device(), iso('2/1'), point('2/1')];
    linkIsolations(all, {'i2/1': 'p2/1'});
    final record = all[1], p = all.last;
    expect(pointsOf(all, record), hasLength(2));
    expect((p.amps, p.maker, record.amps), (16, 'ABC', 16));
    expect(rcdSource(all, p)?.id, 'd');
    expect(unlinked(all).isolations, isEmpty);
    expect(record.iso, {'L-PE': '>999'});
  });
}
