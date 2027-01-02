import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/test_kind.dart';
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

  testWidgets('Enter za Enterem: każdy wynik trafia do kolejnego punktu', (
    t,
  ) async {
    t.view.physicalSize = const Size(1300, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        for (var i = 1; i <= 3; i++) Circuit(name: 'Gniazdo $i', amps: 16),
      ],
    );
    final saved = <double?>[];
    await t.pumpWidget(
      MaterialApp(
        home: QuickEntry(
          AppData(openDatabase(null), '.'),
          p,
          Test.loop,
          QuickEntry.waiting(p, Test.loop),
          save: (c) => saved.add(c.zs),
        ),
      ),
    );
    await t.pumpAndSettle();
    for (final value in ['0,5', '0,6', '0,7']) {
      // bez szukania pola: pisze klawiatura, która jest już otwarta
      t.testTextInput.enterText(value);
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }
    expect(saved, [.5, .6, .7]);
  });

  testWidgets('izolacja uzupełnia tylko brakujące pary', (t) async {
    t.view.physicalSize = const Size(1300, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        Circuit(name: 'Obwód', amps: 16, zs: .5)..iso['L-PE'] = '1660',
      ],
    );
    Circuit? saved;
    await t.pumpWidget(
      MaterialApp(
        // pętla jest kompletna, więc ekran sam przechodzi do izolacji
        home: QuickEntry(
          AppData(openDatabase(null), '.'),
          p,
          Test.loop,
          QuickEntry.waiting(p, Test.loop),
          save: (c) => saved = c,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('L-N, N-PE [MΩ], np. >999'), findsOneWidget);
    await t.enterText(find.byType(TextField), '>999');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(saved!.iso, {'L-PE': '1660', 'L-N': '>999', 'N-PE': '>999'});
  });

  testWidgets('RCD: czas, prąd i 5×IΔn kolejnymi „Enter”', (t) async {
    t.view.physicalSize = const Size(1300, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        for (final id in ['a', 'b'])
          Circuit(
            id: id,
            rcdMa: 30,
            rcdType: 'A',
            noLoop: true,
            isoShared: true,
          ),
      ],
    );
    final saved = <Circuit>[];
    await t.pumpWidget(
      MaterialApp(
        home: QuickEntry(
          AppData(openDatabase(null), '.'),
          p,
          Test.rcd,
          QuickEntry.waiting(p, Test.rcd),
          save: saved.add,
        ),
      ),
    );
    await t.pumpAndSettle();
    for (final value in ['19', '24', '16', '21', '23', '']) {
      t.testTextInput.enterText(value);
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }
    expect(saved.map((c) => (c.rcdTime, c.rcdTrip, c.rcdTime5)), [
      (19, 24, 16),
      (21, 23, null),
    ]);
  });
}
