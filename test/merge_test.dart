import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/merge.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/merge_points.dart';

void main() {
  test('pętla, izolacja i RCD z trzech komórek w jeden punkt', () {
    final loop = Circuit(id: 'a', symbol: 'F1', zs: 0.45, amps: 16)
      ..isoShared = true;
    final iso = Circuit(id: 'b', iso: {'L-PE': '>999'}, testVoltage: 1000)
      ..noLoop = true;
    final rcd = Circuit(id: 'c', rcdMa: 30, rcdType: 'A', rcdTime: 18)
      ..noLoop = true
      ..isoShared = true;
    final p = Protocol(circuits: [loop, iso, rcd]);

    expect(mergeConflicts(loop, [iso, rcd]), isEmpty);
    mergeCircuits(p, loop, [iso, rcd]);
    expect(p.circuits, [loop]);
    expect((loop.zs, loop.amps, loop.testVoltage), (0.45, 16, 1000));
    expect(loop.iso, {'L-PE': '>999'});
    expect((loop.rcdMa, loop.rcdType, loop.rcdTime), (30, 'A', 18));
    expect(
      (loop.noLoop, loop.isoShared, loop.rcdShared),
      (false, false, false),
    );
    expect(mergedIds(p), {'b', 'c'});
  });

  test('różne wyniki są wymienione, a zostaje wynik wybranego punktu', () {
    final a = Circuit(id: 'a', zs: 0.45);
    final b = Circuit(id: 'b', zs: 0.61, pe: 0.2);
    expect(mergeConflicts(a, [b]), [
      isA<MergeConflict>()
          .having((c) => c.label, 'label', 'Zs')
          .having((c) => c.kept, 'kept', '0,45')
          .having((c) => c.dropped, 'dropped', ['0,61']),
    ]);
    final p = Protocol(circuits: [a, b]);
    mergeCircuits(p, a, [b]);
    expect((a.zs, a.pe), (0.45, 0.2));
  });

  testWidgets('okno łączenia: wybór punktów, konflikt i potwierdzenie', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(900, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Protocol(
      circuits: [
        Circuit(id: 'a', name: 'Pętla', zs: 0.45),
        Circuit(id: 'b', name: 'Druga', zs: 0.61),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => mergePoints(context, p, (f) => f()),
              child: const Text('start'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.tap(find.byType(CheckboxListTile).last);
    await tester.pump();
    await tester.tap(find.text('Dalej'));
    await tester.pumpAndSettle();
    expect(find.text('Zs: zostaje 0,45, przepada 0,61'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Druga'));
    await tester.pump();
    expect(find.text('Zs: zostaje 0,61, przepada 0,45'), findsOneWidget);
    await tester.tap(find.text('Połącz'));
    await tester.pumpAndSettle();
    expect([for (final c in p.circuits) (c.id, c.zs)], [('b', 0.61)]);
  });
}
