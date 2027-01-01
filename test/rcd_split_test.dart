import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/ui/protocol_imports.dart';

void main() {
  Circuit mixed() => Circuit(
    id: 'mpi-1-1-0',
    name: 'Pomiar 1/1',
    zs: 0.82,
    rcdMa: 30,
    rcdType: 'AC',
    rcdTime: 19,
    rcdTrip: 21,
    amps: 16,
    isoShared: true,
  );

  test('RCD dostaje własny punkt, a pętla zostaje za wyłącznikiem', () {
    final p = Protocol(circuits: [mixed()]);
    splitProtocolRcd(p, p.circuits);

    final [loop, rcd] = p.circuits;
    expect((loop.zs, loop.rcdShared, loop.rcdTime), (0.82, true, null));
    expect(loop.testsRcd, isFalse);
    expect(
      (rcd.zs, rcd.testsRcd, rcd.rcdTime, rcd.rcdTrip),
      (null, true, 19, 21),
    );
    expect(rcd.name, 'Pomiar 1/1 (RCD)');
    expect(rcdOnly(rcd), isTrue);
    expect(missingShared(p.circuits).where((s) => s.contains('RCD')), isEmpty);
    // punkt z samym RCD nie zgłasza braku izolacji
    expect(missingShared([rcd]), isEmpty);
    splitProtocolRcd(p, p.circuits);
    expect(p.circuits, hasLength(2));
  });

  testWidgets('starszy protokół: rozdzielenie i osobne okna', (tester) async {
    tester.view
      ..physicalSize = const Size(900, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Protocol(circuits: [mixed()..amps = null]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, refresh) =>
                MissingFuseBar(p, change: ([f]) => refresh(() => f?.call())),
          ),
        ),
      ),
    );
    await tester.tap(find.textContaining('Do uzupełnienia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oddziel RCD od pętli (1)'));
    await tester.pumpAndSettle();
    expect(p.circuits, hasLength(2));

    await tester.tap(find.textContaining('Do uzupełnienia'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('po kolei (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Wyłącznik (zabezpieczenie)'), findsOneWidget);
    expect(find.text('Różnicówka (RCD)'), findsNothing);
    await tester.tap(find.text('16 A'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Do uzupełnienia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dane RCD (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Różnicówka (RCD)'), findsOneWidget);
    expect(find.text('Wyłącznik (zabezpieczenie)'), findsNothing);
    expect(find.text('16 A'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'A'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Hager'));
    await tester.pump();
    await tester.tap(find.text('Zapisz RCD i dalej'));
    await tester.pumpAndSettle();

    for (final c in p.circuits) {
      expect((c.rcdType, c.rcdMaker), ('A', 'Hager'));
    }
    expect(p.circuits.last.amps, isNull);
  });
}
