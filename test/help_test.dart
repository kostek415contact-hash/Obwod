import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/help.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';
import 'package:obwod/modules/protocols/ui/step_bar.dart';

Future<void> ctrl(WidgetTester t, LogicalKeyboardKey key) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(key);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pumpAndSettle();
}

void main() {
  test('pomoc jest dla każdego kroku', () {
    expect(stepHelp, hasLength(stepNames.length));
  });

  testWidgets('cofanie, szukanie punktu i lista skrótów', (t) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final p = Protocol(circuits: [Circuit(name: 'Gniazdo 1', amps: 16)]);
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    // nowy punkt z klawiatury i jego cofnięcie
    await t.tap(find.byTooltip('Pomoc i narzędzia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Szukaj punktu'));
    await t.pumpAndSettle();
    expect(find.text('Gniazdo 1'), findsWidgets);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Pomoc i narzędzia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Jak wypełnić ten krok'));
    await t.pumpAndSettle();
    expect(find.text('Jak wypełnić: Pomiary'), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Pomoc i narzędzia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Skróty klawiszowe'));
    await t.pumpAndSettle();
    expect(find.text('Ctrl+Z'), findsOneWidget);
    await t.tap(find.text('Zamknij'));
    await t.pumpAndSettle();
  });

  testWidgets('Ctrl+Z przywraca usunięte oceny oględzin', (t) async {
    final app = AppData(openDatabase(null), '.');
    final p = Protocol(circuits: [Circuit(name: 'Gniazdo 1', amps: 16)]);
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.textContaining('2. Oględziny'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('2. Oględziny'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj oględziny'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.add).last);
    await t.pumpAndSettle();
    // klawisz 1 ocenia pierwszy punkt
    await t.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
    await t.pumpAndSettle();
    expect(p.forms.values.where((v) => v == 'C'), hasLength(1));
    await t.pageBack();
    await t.pumpAndSettle();
    await ctrl(t, LogicalKeyboardKey.keyZ);
    expect(p.forms.values.where((v) => v == 'C'), isEmpty);
  });
}
