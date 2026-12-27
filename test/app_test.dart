import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/photos/photos_screen.dart';
import 'package:obwod/modules/photos/photos.dart';
import 'package:obwod/modules/clients/clients.dart';
import 'package:obwod/modules/users/users_screen.dart';
import 'package:obwod/modules/pricelist/pricelist.dart';

void main() {
  for (final size in const [Size(360, 740), Size(1280, 800)]) {
    testWidgets('nowa wycena z cennika, ekran ${size.width.toInt()}', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      app.prices.save(
        PriceItem(
          name: 'Punkt gniazdowy z bardzo długą nazwą pozycji',
          price: 100000000,
        ),
      );
      await t.pumpWidget(ObwodApp(app));
      await t.tap(find.text('Nowa wycena'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj z cennika'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Punkt gniazdowy'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Gotowe'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Więcej'));
      await t.pumpAndSettle();
      expect(app.quotes.all().single.lines.single.qty, 2000);
      await t.scrollUntilVisible(
        find.text('10%'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await t.ensureVisible(find.text('10%'));
      await t.pumpAndSettle();
      await t.tap(find.text('10%'));
      await t.pumpAndSettle();
      expect(app.quotes.all().single.discount, 20000000);
      expect(t.takeException(), isNull);
    });

    testWidgets(
      'wszystkie zakładki i dodanie klienta, ekran ${size.width.toInt()}',
      (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final app = AppData(openDatabase(null), '.');
        await t.pumpWidget(ObwodApp(app));
        for (final label in [
          'Cennik',
          'Ustawienia',
          'Protokoły',
          'Zakupy',
          'Klienci',
        ]) {
          await t.tap(find.text(label).last);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }
        await t.tap(find.text('Dodaj klienta'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).at(1), 'Jan');
        await t.tap(find.text('Zapisz'));
        await t.pumpAndSettle();
        expect(find.text('Podaj nazwę klienta.'), findsNothing);
      },
    );
  }

  testWidgets('zakupy: ręczne dodanie i odhaczenie, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(ObwodApp(app));
    await t.tap(find.text('Zakupy'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj ręcznie'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Taśma');
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    expect(app.shopping.all().single.done, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('ekran synchronizacji, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ObwodApp(AppData(openDatabase(null), '.')));
    await t.tap(find.text('Ustawienia'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Synchronizacja z serwerem'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.text('Synchronizacja z serwerem'));
    await t.pumpAndSettle();
    await t.tap(find.text('Synchronizacja z serwerem'));
    await t.pumpAndSettle();
    expect(find.text('Zaloguj'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('okno nowego konta, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: UsersScreen(app)));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Dodaj'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Nowe konto'), findsOneWidget);
    expect(find.text('Może zmieniać cennik'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('zdjęcia: pomieszczenia, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final client = Client(name: 'Jan');
    app.clients.save(client);
    app.photos.save(
      Photo(
        id: 'a' * 32,
        clientId: client.id,
        ext: 'jpg',
        createdAt: 1,
        room: 'Kuchnia',
      ),
    );
    await t.pumpWidget(MaterialApp(home: PhotosScreen(app, client)));
    expect(find.text('Kuchnia (1)'), findsOneWidget);
    await t.tap(find.text('Dodaj zdjęcia'));
    await t.pumpAndSettle();
    expect(find.text('Pomieszczenie'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final size in [const Size(360, 700), const Size(1100, 800)]) {
    testWidgets('protokół z obwodem, ekran ${size.width.toInt()}', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      await t.pumpWidget(ObwodApp(app));
      await t.tap(find.text('Protokoły').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Nowy protokół'));
      await t.pumpAndSettle();
      await t.tap(find.text('Obwód'));
      await t.pumpAndSettle();
      for (final (key, value) in [
        ('Pętla zwarcia Zs [Ω]', '1,2'),
        ('L-N 0', '500'),
      ]) {
        final field = find.byKey(ValueKey(key));
        await t.ensureVisible(field);
        await t.enterText(field, value);
      }
      final fill = find.text('Uzupełnij puste pierwszą wartością');
      await t.ensureVisible(fill);
      await t.pumpAndSettle();
      await t.tap(fill);
      await t.pump();
      expect(find.text('Ocena: pozytywna'), findsOneWidget);
      await t.tap(find.text('Zapisz'));
      await t.pumpAndSettle();
      expect(app.protocols.all().single.circuits.single.zs, 1.2);
      expect(t.takeException(), isNull);
    });
  }
}
