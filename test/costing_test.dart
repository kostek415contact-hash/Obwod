import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/protocols/data/costing.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

import 'support/nav.dart';

Protocol sample() => Protocol(
  number: '7',
  circuits: [
    Circuit(zs: 0.5, iso: {'L-N': '500'}, rcdMa: 30, rcdTime: 20),
    Circuit(zs: 0.6, isoShared: true, rcdMa: 30, rcdShared: true),
    Circuit(zs: 0.4, phases: 3, pe: 0.2),
    Circuit(),
  ],
);

void main() {
  test('liczy tylko wykonane pomiary', () {
    final p = sample()..forms['motors'] = '1';
    addMachineRow(p, 'motors', 'a').set('UVW-PE', '100');
    addMachineRow(p, 'motors', 'b');
    expect(
      {for (final w in measuredWorks(p)) w.key: w.count},
      {'loop1': 2, 'loop3': 1, 'rcd': 1, 'iso1': 1, 'pe': 1, 'motors': 1},
    );
    expect(measuredWorks(Protocol()), isEmpty);
  });

  testWidgets('wycena z protokołu, ceny zapamiętane w cenniku', (t) async {
    t.view.physicalSize = const Size(360, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.protocols.save(sample()..title = 'Dom testowy');
    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Protokoły');
    await t.tap(find.textContaining('Dom testowy'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Wycena pomiarów'));
    await t.pumpAndSettle();
    final price = find.widgetWithText(TextField, 'Cena netto [zł]').first;
    await t.enterText(price, '10');
    await t.tap(find.text('Utwórz wycenę'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tak'));
    await t.pumpAndSettle();
    final quote = app.quotes.all().single;
    expect([quote.title, quote.net], ['Pomiary, protokół nr 7', 2000]);
    expect(app.prices.all().single.price, 1000);
  });
}
