import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';

import 'support/nav.dart';
import 'support/table_view.dart';

void main() {
  testWidgets('klienci na komputerze są tabelą', (t) async {
    t.view.physicalSize = const Size(1920, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.clients.save(Client(name: 'Jan Testowy', email: 'jan@example.com'));
    await t.pumpWidget(ObwodApp(app));
    await t.pumpAndSettle();
    await openModule(t, 'Klienci');
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('jan@example.com'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('seria punktów z podglądem i struktura obiektu', (t) async {
    t.view.physicalSize = const Size(1150, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final p = blankProtocol(app);
    p.circuits.add(Circuit(name: 'Gniazdo', floor: 'Parter', room: 'Salon'));
    app.protocols.save(p);
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    await showTable(t);
    await t.tap(find.text('Struktura obiektu'));
    await t.pumpAndSettle();
    await t.tap(find.text('Salon'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj serię tutaj'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '3');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Dodaj punkty: 3'));
    await t.tap(find.text('Dodaj punkty: 3'));
    await t.pumpAndSettle();
    // trzy nowe punkty i różnicówka jako osobna pozycja
    expect(p.circuits.length, 5);
    expect(p.circuits.where((c) => c.room == 'Salon').length, 5);
    // odczyty nowych punktów zostają puste
    expect(p.circuits.where((c) => c.zs != null), isEmpty);

    await t.tap(find.text('Zmień nazwę'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Jadalnia');
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(p.circuits.every((c) => c.room == 'Jadalnia'), isTrue);

    // puste pomieszczenie zostaje, a punkt można do niego przeciągnąć
    await t.tap(find.text('+ Pomieszczenie'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Spiżarnia');
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(find.text('Spiżarnia'), findsOneWidget);
    await t.tap(find.text('Jadalnia'));
    await t.pumpAndSettle();
    final from = t.getCenter(find.byIcon(Icons.drag_indicator).first);
    final g = await t.startGesture(from);
    await t.pump(const Duration(milliseconds: 50));
    await g.moveTo(t.getCenter(find.text('Spiżarnia')));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(p.circuits.where((c) => c.room == 'Spiżarnia').length, 1);
    await t.pumpWidget(const SizedBox());
  });
}
