import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/bulk.dart';
import 'package:obwod/modules/protocols/data/merge.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';

import 'support/table_view.dart';

void main() {
  test('nowa różnicówka dostaje własny punkt, obwód jeden pomiar izolacji', () {
    final points = buildBatch(
      [],
      kind: 'Gniazdo',
      count: 3,
      room: 'Kuchnia',
      rcd: RcdChoice.fresh,
      rcdType: 'A',
    );
    expect(points.map((c) => c.name), [
      'RCD 30 mA',
      'Gniazdo 1',
      'Gniazdo 2',
      'Gniazdo 3',
    ]);
    expect(points.map((c) => c.testsRcd), [true, false, false, false]);
    expect(points.map((c) => c.isoShared), [true, false, true, true]);
    expect({for (final c in points.skip(1)) c.symbol}, {'F1'});
    expect(missingShared(points), isEmpty);
    // ta sama różnicówka nie dodaje drugiego badania
    final next = buildBatch(
      points,
      kind: 'Płyta',
      count: 1,
      room: 'Kuchnia',
      rcd: RcdChoice.same,
    );
    expect(next.single.name, 'Płyta');
    expect((next.single.symbol, next.single.rcdType), ('F2', 'A'));
    expect(next.single.rcdShared, true);
  });

  test('„Bez RCD” nie kasuje wpisanego badania', () {
    final read = Circuit(rcdMa: 30, rcdTime: 24);
    final plain = Circuit(rcdMa: 30, rcdShared: true);
    expect(setRcd([read, plain], null, 'AC'), 1);
    expect((read.rcdTime, plain.hasRcd), (24, false));
    setRcd([plain], 30, 'A');
    expect(plain.testsRcd, false);
  });

  test('fazy do połączenia tylko bez sprzecznych wyników', () {
    List<Circuit> plate(double? other) => [
      Circuit(name: 'Płyta (L1)', zs: 0.4, iso: {'L-PE': '500'}),
      Circuit(name: 'Płyta (L2)', zs: other, iso: {'L-PE': '480'}),
    ];
    expect(phaseGroups(plate(null)).single, hasLength(2));
    expect(phaseGroups(plate(0.5)), isEmpty);
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('dodawanie, zaznaczanie i cofanie, ${width.toInt()}', (
      t,
    ) async {
      t.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      final p = Protocol(circuits: [Circuit(name: 'Gniazdo 1', amps: 16)]);
      await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
      await t.pumpAndSettle();
      await showTable(t);
      await t.tap(find.text('Punkt'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Więcej'));
      await t.pump();
      await t.tap(find.text('Dodaj (2)'));
      await t.pumpAndSettle();
      expect(p.circuits.map((c) => c.name), [
        'Gniazdo 1',
        'Gniazdo 2',
        'Gniazdo 3',
      ]);
      await t.tap(find.text('Zamknij'));
      await t.pumpAndSettle();
      if (width < 900) {
        await t.longPress(find.textContaining('1. Gniazdo 1'));
        await t.pumpAndSettle();
        expect(find.byType(FloatingActionButton), findsNothing);
      } else {
        await t.tap(find.byType(Checkbox).first);
        await t.pumpAndSettle();
      }
      await t.tap(find.text('Usuń'));
      await t.pumpAndSettle();
      await t.tap(find.text('Tak'));
      await t.pumpAndSettle();
      expect(p.circuits, hasLength(2));
      await t.tap(find.text('Cofnij'));
      await t.pumpAndSettle();
      expect(p.circuits, hasLength(3));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('przeciągnięcie numeru na wiersz łączy punkty', (t) async {
    t.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final p = Protocol(
      circuits: [
        Circuit(id: 'a', name: 'Piec', amps: 16, zs: 0.5),
        Circuit(id: 'b', name: 'Piec 2', amps: 16, pe: 0.2),
      ],
    );
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    await showTable(t);
    final drag = await t.startGesture(t.getCenter(find.text('2').last));
    await t.pump(const Duration(milliseconds: 50));
    await drag.moveTo(t.getCenter(find.text('1').last) + const Offset(200, 0));
    await t.pump();
    await drag.up();
    await t.pumpAndSettle();
    expect((p.circuits.single.zs, p.circuits.single.pe), (0.5, 0.2));
    expect(t.takeException(), isNull);
  });

  testWidgets('po połączeniu wynik widać w polu', (t) async {
    t.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Circuit(id: 'a', name: 'Pomiar 1/1', rcdMa: 30, rcdTrip: 24.4);
    final b = Circuit(id: 'b', name: 'Pomiar 1/2', rcdMa: 30, rcdTime: 19);
    final p = Protocol(circuits: [a, b]);
    late StateSetter refresh;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) {
              refresh = set;
              return CircuitTable(
                p,
                groupCircuits(p.circuits),
                Test.rcd,
                numbers: const {'a': 1, 'b': 2},
                selected: null,
                onSelect: (_) {},
                change: (f) => set(f),
                onEdit: (_) {},
                onDuplicate: (_) {},
                onRemove: (_) {},
              );
            },
          ),
        ),
      ),
    );
    expect(find.widgetWithText(TextField, '19'), findsOneWidget);
    refresh(() => mergeCircuits(p, a, [b]));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, '19'), findsOneWidget);
    expect(find.widgetWithText(TextField, '24,4'), findsOneWidget);
  });
}
