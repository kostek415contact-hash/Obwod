import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';

Circuit device(String id, {String from = ''}) => Circuit(
  id: id,
  rcdMa: 30,
  rcdType: 'A',
  rcdFrom: from,
  noLoop: true,
  isoShared: true,
);

void main() {
  test('stary punkt z RCD i pętlą daje różnicówkę i obwód bez strat', () {
    final all = [
      Circuit(id: 'a', name: 'Kuchnia', zs: 0.8, rcdMa: 30, rcdTime: 19),
      Circuit(id: 'b', name: 'Salon', zs: 0.7, rcdMa: 30, rcdShared: true),
    ];
    expect(prepareRcd(all), isTrue);
    expect(all.map((c) => (c.id, rcdOnly(c))), [
      ('a', false),
      ('a-rcd', true),
      ('b', false),
    ]);
    expect((all[0].zs, all[0].rcdTime, all[0].rcdFrom), (0.8, null, 'a-rcd'));
    expect((all[1].rcdTime, all[2].rcdFrom), (19, 'a-rcd'));
    // drugi raz nic już nie zmienia
    final before = [for (final c in all) c.toJson()];
    expect(prepareRcd(all), isFalse);
    expect([for (final c in all) c.toJson()], before);
  });

  test('punkty z samym przypisaniem RCD dzielą jedną różnicówkę', () {
    final all = [
      for (final id in ['a', 'b', 'c']) Circuit(id: id, rcdMa: 30),
    ];
    prepareRcd(all);
    expect(all.where(rcdOnly), hasLength(1));
    expect(all.where((c) => c.rcdShared), hasLength(3));
  });

  test('RCBO zostaje jednym wierszem', () {
    final all = [Circuit(id: 'z', rcbo: true, rcdMa: 30, rcdTime: 20, zs: 1)];
    expect(prepareRcd(all), isFalse);
    expect(rcdTree(all).protected.single.device, isFalse);
    final copy = all.single.blankCopy();
    expect((copy.rcbo, copy.testsRcd), (true, true));
    expect(Circuit.fromJson(all.single.toJson()).rcbo, isTrue);
  });

  test('dwa poziomy różnicówek i obwody bez różnicówki', () {
    final all = [
      device('main'),
      device('low', from: 'main'),
      Circuit(id: 'x'),
      Circuit(id: 'y'),
    ];
    placeUnder(all, all[2], all[1]);
    final tree = rcdTree(all);
    expect(tree.protected.map((r) => (r.c.id, r.depth)), [
      ('main', 0),
      ('low', 1),
      ('x', 2),
    ]);
    expect(tree.open.single.id, 'y');
    // pętli między różnicówkami nie da się ustawić
    placeUnder(all, all[0], all[1]);
    expect(all[0].rcdFrom, '');
    placeUnder(all, all[2], null);
    expect(all[2].hasRcd, isFalse);
  });

  test('rozdzielnice są osobnymi drzewami', () {
    final all = [device('a'), device('b')..board = 'RP1'];
    expect(boardsOf(all), ['', 'RP1']);
    expect(rcdTree(all, 'RP1').protected.single.c.id, 'b');
  });

  test('przeniesienie różnicówki zabiera obwody za nią', () {
    final all = [device('main'), device('low', from: 'main'), Circuit(id: 'x')];
    placeUnder(all, all[2], all[1]);
    expect(rcdMark(all, all[2]), 'RCD2');
    moveToBoard(all, all[1], 'RP1');
    expect(all.map((c) => c.board), ['', 'RP1', 'RP1']);
    expect((all[1].rcdFrom, all[2].rcdFrom), ('', 'low'));
  });

  test('szybko dodane obwody wskazują nową różnicówkę', () {
    final added = buildBatch(
      [],
      kind: 'Gniazdo',
      count: 2,
      rcd: RcdChoice.fresh,
    );
    final d = added.first;
    expect(rcdOnly(d), isTrue);
    expect(added.skip(1).map((c) => c.rcdFrom), [d.id, d.id]);
  });

  for (final width in [380.0, 1300.0]) {
    testWidgets('drzewo: przypisanie i osobne panele, $width', (t) async {
      t.view
        ..physicalSize = Size(width, 850)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      final p = Protocol(
        circuits: [
          device('d'),
          Circuit(id: 'g', name: 'Gniazda', amps: 16, zs: 0.6),
        ],
      );
      await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
      await t.pumpAndSettle();
      expect(find.text('Bez różnicówki'), findsOneWidget);
      await t.tap(find.byType(Checkbox).first);
      await t.pump();
      await t.tap(find.text('→ RCD1'));
      await t.pumpAndSettle();
      expect(p.circuits.last.rcdFrom, 'd');
      // nagłówek zostaje: tam przeciąga się to, co ma wyjść spod różnicówki
      expect(find.text('za RCD1'), findsNothing);

      await t.tap(find.text('Gniazda'));
      await t.pumpAndSettle();
      expect(find.text('Charakterystyka'), findsOneWidget);
      expect(find.text('IΔn [mA]'), findsNothing);
      await t.tap(find.widgetWithText(ChoiceChip, '25'));
      await t.pumpAndSettle();
      expect(p.circuits.last.amps, 25);
      expect(t.takeException(), isNull);
      if (width < 980) {
        await t.ensureVisible(find.text('Gotowe'));
        await t.tap(find.text('Gotowe'));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('RCD1').first);
      await t.pumpAndSettle();
      expect(find.text('IΔn [mA]'), findsOneWidget);
      expect(find.text('Charakterystyka'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
