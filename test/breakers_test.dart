import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';

Circuit device() =>
    Circuit(id: 'd', rcdMa: 30, rcdType: 'A', noLoop: true, isoShared: true);

Circuit socket(String id, {String symbol = 'F1', bool shared = true}) =>
    Circuit(
      id: id,
      name: 'Gniazdo $id',
      symbol: symbol,
      amps: 16,
      zs: 0.5,
      isoShared: shared,
    );

void main() {
  test('dodany punkt bierze zabezpieczenie i różnicówkę obwodu', () {
    final all = [
      device(),
      socket('1', shared: false)
        ..rcdMa = 30
        ..rcdShared = true
        ..rcdFrom = 'd',
    ];
    final c = addPoint(all, all[1], zs: 0.8);
    expect(c.name, 'Gniazdo 2');
    expect((c.symbol, c.amps, c.rcdFrom, c.isoShared), ('F1', 16, 'd', true));
    expect(pointsOf(all, c), [all[1], c]);
    expect(c.zs, 0.8);
  });

  test('łączenie w jeden obwód nie gubi odczytów izolacji', () {
    final all = [
      socket('1', symbol: '', shared: false)..iso['L-PE'] = '>999',
      socket('2', symbol: 'F7', shared: false)
        ..amps = 10
        ..iso['L-PE'] = '500',
      socket('3', symbol: ''),
    ];
    joinBreaker(all, [all[1], all[2]], all[0]);
    expect(pointsOf(all, all[0]), hasLength(3));
    expect(all.map((c) => c.amps).toSet(), {16});
    expect(all.map((c) => c.iso['L-PE']), ['>999', '500', null]);
    expect(all.map((c) => c.isoShared), [false, false, true]);

    leaveBreaker(all, all[0]);
    expect(pointsOf(all, all[0]), [all[0]]);
    expect(pointsOf(all, all[1]), [all[1], all[2]]);
  });

  test('punkty za RCBO należą do jego obwodu', () {
    final all = [
      socket('1', shared: false)
        ..rcbo = true
        ..rcdMa = 30
        ..rcdTime = 20,
    ];
    final c = addPoint(all, all[0]);
    expect((c.testsRcd, c.rcbo, c.rcdFrom), (false, false, '1'));
    expect(pointsOf(all, all[0]), hasLength(2));
    expect(all.where(rcdOnly), isEmpty);
  });

  test('usunięcie i odejście punktu zostawia izolację w obwodzie', () {
    final all = [
      socket('1', shared: false)..iso['L-PE'] = '>999',
      socket('2'),
      socket('3'),
    ];
    handOver(all, all[0]);
    all.removeAt(0);
    expect((all[0].iso['L-PE'], all[0].isoShared), ('>999', false));
    final first = all[0];
    leaveBreaker(all, first);
    expect(first.iso, isEmpty);
    expect(all[1].iso['L-PE'], '>999');
  });

  test('Zs i izolacja z komórki miernika się rozdzielają', () {
    final all = [
      for (final n in [4, 5])
        Circuit(id: '$n', name: 'Pomiar 1/$n', zs: 0.62, testVoltage: 500)
          ..iso['L-PE'] = '>2000',
    ];
    expect(prepareRcd(all), isTrue);
    expect(all.map((c) => c.name), [
      'Izolacja 1/4',
      'Pomiar 1/4',
      'Izolacja 1/5',
      'Pomiar 1/5',
    ]);
    expect(all.map(isoOnly), [true, false, true, false]);
    expect((all[1].zs, all[1].iso.length, all[1].isoShared), (0.62, 0, true));
    expect(prepareRcd(all), isFalse);

    all[1].amps = 16;
    joinBreaker(all, [all[1], all[3]], all[0]);
    expect(pointsOf(all, all[0]), hasLength(3));
    expect((all[0].amps, all[3].amps), (16, 16));
    expect(all[0].iso['L-PE'], '>2000');
  });

  for (final width in [390.0, 1300.0]) {
    testWidgets('jedna izolacja i wiele Zs w drzewie, $width', (t) async {
      t.view
        ..physicalSize = Size(width, 850)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      final p = Protocol(circuits: [socket('1', shared: false), socket('2')]);
      await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
      await t.pumpAndSettle();
      expect(find.text('F1 · Gniazdo'), findsOneWidget);

      await t.tap(find.text('punkt'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Zs [Ω]'), '0,9');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Zs [Ω]'), '1,1');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(p.circuits.map((c) => c.zs), [0.5, 0.5, 0.9, 1.1]);
      expect(p.circuits.map((c) => c.symbol).toSet(), {'F1'});

      // zmiana w obwodzie dotyczy wszystkich punktów
      await t.tap(find.text('F1 · Gniazdo'));
      await t.pumpAndSettle();
      expect(find.text('Zs L-PE [Ω]'), findsNothing);
      await t.ensureVisible(find.widgetWithText(ChoiceChip, '10'));
      await t.tap(find.widgetWithText(ChoiceChip, '10'));
      await t.pumpAndSettle();
      expect(p.circuits.map((c) => c.amps).toSet(), {10});
      expect(t.takeException(), isNull);
    });
  }
}
