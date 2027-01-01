import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/merge.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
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

  testWidgets('przy różnych wynikach pyta, który punkt zostaje', (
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
              onPressed: () =>
                  mergePoints(context, p, (f) => f(), [...p.circuits]),
              child: const Text('start'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    expect(find.text('Zs:'), findsOneWidget);
    // zostaje punkt „Pętla”, ale z wynikiem drugiego
    await tester.tap(find.widgetWithText(ChoiceChip, '0,61'));
    await tester.pump();
    await tester.tap(find.text('Połącz'));
    await tester.pumpAndSettle();
    expect([for (final c in p.circuits) (c.id, c.zs)], [('a', 0.61)]);
  });

  test('izolacja z trzech faz nie nadpisuje się', () {
    Circuit phase(String l, String value) =>
        Circuit(id: l, name: 'Obwód (L$l)', iso: {'L-PE': value, 'N-PE': '500'})
          ..noLoop = true;
    final a = phase('1', '100'), b = phase('2', '200'), c = phase('3', '300');
    final p = Protocol(circuits: [a, b, c]);

    expect(mergeConflicts(a, [b, c]), isEmpty);
    mergeCircuits(p, a, [b, c]);
    expect((a.name, a.phases), ('Obwód', 3));
    expect(a.iso, {
      'L1-PE': '100',
      'L2-PE': '200',
      'L3-PE': '300',
      'N-PE': '500',
    });
  });

  testWidgets('wiersze zaznacza się na liście pomiarów', (tester) async {
    tester.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Protocol(
      circuits: [
        Circuit(id: 'a', zs: 0.45),
        Circuit(id: 'b', pe: 0.2),
      ],
    );
    final marked = <String>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, refresh) => CircuitTable(
              p,
              groupCircuits(p.circuits),
              Test.loop,
              sheet: true,
              numbers: const {'a': 1, 'b': 2},
              selected: null,
              onSelect: (_) {},
              change: (f) => f(),
              onEdit: (_) {},
              onDuplicate: (_) {},
              onRemove: (_) {},
              marked: marked,
              onMark: (c) => refresh(
                () => marked.contains(c.id)
                    ? marked.remove(c.id)
                    : marked.add(c.id),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pump();
    expect(marked, {'a', 'b'});
  });
}
