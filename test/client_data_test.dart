import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/client_data.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/client_section.dart';

void main() {
  Client card() =>
      Client(name: 'Jan Testowy', phone: '600000000', city: 'Testowo');

  test(
    'własne dane protokołu nie zmieniają karty, dopóki się ich nie zapisze',
    () {
      final c = card();
      final p = Protocol();
      setClientValue(p, c, ClientField.city, 'Wzorowo');
      expect(protocolClient(p, c)!.city, 'Wzorowo');
      expect(c.city, 'Testowo');
      // powrót do wartości z karty nie zostawia kopii
      setClientValue(p, c, ClientField.city, 'Testowo');
      expect(differsFromCard(p, c), isFalse);
      setClientValue(p, c, ClientField.phone, '');
      expect(protocolClient(p, c)!.phone, '');
      saveToCard(p, c);
      expect([c.phone, c.name], ['', 'Jan Testowy']);
      expect(differsFromCard(p, c), isFalse);
      expect(protocolClient(p, null), isNull);
    },
  );

  testWidgets('zapis do karty klienta z protokołu', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final c = card();
    app.clients.save(c);
    final p = Protocol(clientId: c.id);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => SingleChildScrollView(
              child: ClientSection(
                app,
                p,
                onChoose: () {},
                change: (f) => set(f),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Dane klienta'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextFormField, 'Miejscowość'),
      'Wzorowo',
    );
    await t.pumpAndSettle();
    expect(app.clients.byId(c.id)!.city, 'Testowo');
    final save = find.text('Zapisz w karcie klienta');
    await t.ensureVisible(save);
    await t.pumpAndSettle();
    await t.tap(save);
    await t.pumpAndSettle();
    expect(app.clients.byId(c.id)!.city, 'Wzorowo');
    expect(save, findsNothing);
    expect(t.takeException(), isNull);
  });
}
