import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/sync/data/crdt/change_log.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';
import 'package:obwod/modules/sync/ui/history_screen.dart';
import 'package:obwod/modules/sync/ui/sync_screen.dart';

/// „Sprawdź” i historia zmian bez serwera: zmiany drugiego urządzenia
/// składamy na miejscu.
void main() {
  testWidgets('dwie ceny: karta „Sprawdź”, przywrócenie i historia', (t) async {
    t.view.physicalSize = const Size(420, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.settings.set('crdt.joined', '1');
    final item = PriceItem(name: 'Gniazdo podwójne', price: 8000);
    app.prices.save(item);
    expect(app.sync.capture(), greaterThan(0));
    // drugie urządzenie zna pierwszą wersję
    final other = ChangeLog(HlcClock('telefon'), author: 'jan@test.pl')
      ..add(app.sync.stored('item', item.id));

    app.prices.save(PriceItem(id: item.id, name: item.name, price: 9500));
    app.sync.capture();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    final theirs = other.record(
      'item',
      item.id,
      Doc({...readDocs(app.db, 'item')[item.id]!.data, 'price': 9000}),
    );
    final result = SyncResult();
    app.sync.merge(theirs, result, {});
    expect(result.conflicts, 1);
    expect(app.prices.all().single.price, 9000);
    expect(app.sync.hasPending(), isTrue);

    await t.pumpWidget(MaterialApp(home: SyncScreen(app)));
    await t.pumpAndSettle();
    expect(find.text('Sprawdź: zmienione na dwóch (1)'), findsOneWidget);
    expect(find.textContaining('· obowiązuje'), findsOneWidget);
    await t.tap(find.textContaining('Przywróć 95'));
    await t.pumpAndSettle();
    expect(app.prices.all().single.price, 9500);
    expect(app.sync.conflicts(), isEmpty);

    await t.pumpWidget(MaterialApp(home: HistoryScreen(app)));
    await t.pumpAndSettle();
    expect(find.textContaining('cena: 95'), findsWidgets);
    expect(find.textContaining('jan'), findsWidgets);
  });
}
