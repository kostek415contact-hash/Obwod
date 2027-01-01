import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocol_imports.dart';

void main() {
  testWidgets('zabezpieczenia po kolei i jak poprzedni', (tester) async {
    tester.view
      ..physicalSize = const Size(900, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Protocol(
      circuits: [
        Circuit(id: 'a', name: 'Pomiar 1/1', zs: 0.5),
        Circuit(id: 'b', name: 'Pomiar 1/2', zs: 0.6),
        Circuit(id: 'c', name: 'Pomiar 1/3', zs: 0.7),
      ],
    );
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
    await tester.tap(find.textContaining('po kolei (3)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nazwa punktu'),
      'Gniazda',
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Eaton'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, 'PL6'));
    await tester.tap(find.text('16 A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jak poprzedni: B16'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('C'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 A'));
    await tester.pumpAndSettle();

    expect(
      [for (final c in p.circuits) '${c.type}${c.amps!.toInt()}'],
      ['B16', 'B16', 'C10'],
    );
    expect(p.circuits.first.name, 'Gniazda');
    expect([
      for (final c in p.circuits) c.breakerProduct,
    ], List.filled(3, 'Eaton PL6'));
    expect(find.textContaining('Do uzupełnienia'), findsNothing);
  });
}
