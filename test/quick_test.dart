import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/quick_entry.dart';

void main() {
  testWidgets('szybkie wpisywanie: odczyt, Enter, następny punkt', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        Circuit(name: 'Gniazdo 1', amps: 16),
        Circuit(name: 'Gniazdo 2', amps: 16),
      ],
    );
    final saved = <String, double?>{};
    await t.pumpWidget(
      MaterialApp(
        home: QuickEntry(
          AppData(openDatabase(null), '.'),
          p,
          Test.loop,
          QuickEntry.waiting(p, Test.loop),
          save: (c) => saved[c.name] = c.zs,
        ),
      ),
    );
    for (final value in ['0,43', '3,1']) {
      await t.enterText(find.byType(TextField), value);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
    }
    expect(saved, {'Gniazdo 1': .43, 'Gniazdo 2': 3.1});
    expect(find.text('Wróć do protokołu'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('po „Dalej” kursor zostaje w polu i można pisać dalej', (
    t,
  ) async {
    t.view.physicalSize = const Size(1600, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        for (var i = 1; i <= 3; i++) Circuit(name: 'Gniazdo $i', amps: 16),
      ],
    );
    final saved = <String, double?>{};
    await t.pumpWidget(
      MaterialApp(
        home: QuickEntry(
          AppData(openDatabase(null), '.'),
          p,
          Test.loop,
          QuickEntry.waiting(p, Test.loop),
          save: (c) => saved[c.name] = c.zs,
        ),
      ),
    );
    await t.pumpAndSettle();
    for (final value in ['0,43', '0,51', '0,62']) {
      // bez dotykania pola: tak pisze klawiatura komputera
      expect(
        t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
      t.testTextInput.enterText(value);
      await t.pump();
      await t.tap(find.text('Dalej'), kind: PointerDeviceKind.mouse);
      await t.pumpAndSettle();
    }
    expect(saved, {'Gniazdo 1': .43, 'Gniazdo 2': .51, 'Gniazdo 3': .62});
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
