import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

import 'support/nav.dart';

void main() {
  test('ustawienia wyglądu: zapis, odczyt i dawne wartości', () {
    const look = Look(theme: 'miedz', big: false, largeText: true);
    final back = Look.decode(look.encode());
    expect(
      (back.theme, back.system, back.big, back.largeText, back.compact),
      ('miedz', false, false, true, false),
    );
    expect(Look.decode('dark').theme, 'noc');
    expect(Look.decode('light').system, false);
    expect(Look.decode('').system, true);
    expect(Look.decode('nieznany,').theme, 'warsztat');
    expect(
      const Look(system: true).palette(Brightness.dark).brightness,
      Brightness.dark,
    );
  });

  for (final theme in palettes.keys) {
    for (final size in const [Size(360, 640), Size(1280, 800)]) {
      testWidgets('ekrany w motywie $theme, ${size.width.toInt()}', (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final app = AppData(openDatabase(null), '.');
        app.setLook(Look(theme: theme, largeText: true));
        final client = Client(name: 'Adam z bardzo długim nazwiskiem');
        client.address = 'ul. Przykładowa 4, 00-000 Miasto';
        client.phone = '600000000';
        app.clients.save(client);
        app.quotes.save(Quote(clientId: client.id, draft: true));
        await t.pumpWidget(ObwodApp(app));
        for (final label in ['Dziś', 'Wyceny', 'Klienci', 'Zakupy']) {
          await openModule(t, label);
          expect(t.takeException(), isNull, reason: label);
        }
        await openModule(t, 'Klienci');
        await t.tap(find.textContaining('Adam').first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'karta klienta');
        await t.tap(find.text('Nowa wycena'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'wycena');
        for (final label in ['Zlecenia', 'Protokoły', 'Cennik']) {
          await openModule(t, label);
          expect(t.takeException(), isNull, reason: label);
        }
      });
    }
  }
}
