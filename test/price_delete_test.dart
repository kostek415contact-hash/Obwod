import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

import 'support/nav.dart';

void main() {
  testWidgets('pozycję cennika usuwa się z jej okna', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.prices.save(PriceItem(name: 'Montaż gniazda', price: 4500));
    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Cennik');
    // na liście nie ma kosza, żeby nie usunąć przypadkiem
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    await t.tap(find.text('Montaż gniazda'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Usuń pozycję'));
    await t.pumpAndSettle();
    await t.tap(find.text('Usuń pozycję'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tak'));
    await t.pumpAndSettle();
    expect(app.prices.all(), isEmpty);
  });
}
