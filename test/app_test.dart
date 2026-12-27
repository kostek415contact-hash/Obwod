import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/boards/label_pdf.dart';
import 'package:obwod/modules/protocols/signature.dart';
import 'package:obwod/modules/protocols/protocols.dart';
import 'package:obwod/modules/boards/boards.dart';
import 'package:obwod/modules/quotes/quotes.dart';
import 'package:obwod/modules/shopping/shopping.dart';
import 'package:obwod/modules/pricelist/markup.dart';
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

  testWidgets('cennik: narzut liczy cenę, a z cennika widać ilość', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(ObwodApp(app));
    await t.tap(find.text('Cennik'));
    await t.pumpAndSettle();
    await t.tap(find.text('Materiały'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj pozycję'));
    await t.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    // lista jednostek nie jest polem tekstowym: nazwa, zakup, narzut, cena, kod
    await t.enterText(fields.at(0), 'Puszka');
    await t.enterText(fields.at(1), '10');
    await t.enterText(fields.at(2), '25');
    await t.enterText(fields.at(4), '5901234123457');
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    final item = app.prices.byCode('5901234123457')!;
    expect((item.buyPrice, item.price, item.unit), (1000, 1250, 'szt.'));
    expect(app.settings.get('markup'), '25');

    await t.tap(find.text('Zakupy'));
    await t.pumpAndSettle();
    await t.tap(find.text('Z cennika'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Dodaj'));
    await t.tap(find.byTooltip('Dodaj'));
    await t.pumpAndSettle();
    expect(app.shopping.quantity(null, 'Puszka', 'szt.'), 2000);
    await t.tap(find.byTooltip('Odejmij'));
    await t.pumpAndSettle();
    expect(app.shopping.all().single.qty, 1000);
    // czytnik USB: kod i Enter
    await t.enterText(find.byType(TextField), '5901234123457');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(app.shopping.all().single.qty, 2000);
    expect(t.takeException(), isNull);
  });

  test('przeliczanie ceny z narzutu', () {
    expect(recalculate(0, '10', '30', ''), ('30', '13.00'));
    expect(recalculate(2, '10', '30', '15'), ('50', '15'));
    expect(recalculate(0, '', '30', '15'), ('30', '15'));
    expect(markupText(0, 100), '');
  });

  testWidgets('karta klienta: historia i przejścia, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final client = Client(name: 'Adam', address: 'Polna 1');
    app.clients.save(client);
    app.shopping.add(ShopItem(clientId: client.id, name: 'Puszka'));
    final item = app.shopping.all().single..done = true;
    app.shopping.save(item);
    app.shopping.archive(item);
    expect(app.shopping.all(), isEmpty);
    expect(app.shopping.history(client.id).single.doneAt, isNotNull);

    await t.pumpWidget(ObwodApp(app));
    await t.tap(find.text('Klienci'));
    await t.pumpAndSettle();
    await t.tap(find.text('Adam'));
    await t.pumpAndSettle();
    await t.tap(find.text('Opis pracy'));
    await t.pumpAndSettle();
    await t.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Wymiana gniazdek',
    );
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(find.text('Wymiana gniazdek'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Pozycji: 1'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await t.drag(find.byType(Scrollable).last, const Offset(0, 2000));
    await t.pumpAndSettle();
    await t.tap(find.text('Nowy protokół'));
    await t.pumpAndSettle();
    expect(find.text('Protokół'), findsWidgets);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Zakupy'));
    await t.pumpAndSettle();
    expect(find.text('Lista jest pusta.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('wycena: podział cennika i usuwanie, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.prices.save(
      PriceItem(kind: ItemKind.labor, name: 'Montaż', price: 100),
    );
    app.prices.save(
      PriceItem(kind: ItemKind.material, name: 'Puszka', price: 200),
    );
    app.quotes.save(Quote(title: 'Do usunięcia'));

    await t.pumpWidget(ObwodApp(app));
    await t.tap(find.textContaining('Do usunięcia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj z cennika'));
    await t.pumpAndSettle();
    expect(find.text('Montaż'), findsOneWidget);
    expect(find.text('Puszka'), findsNothing);
    await t.tap(find.text('Materiały'));
    await t.pumpAndSettle();
    expect(find.text('Puszka'), findsOneWidget);
    expect(find.text('Montaż'), findsNothing);
    await t.tap(find.textContaining('Gotowe'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Usuń wycenę'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tak'));
    await t.pumpAndSettle();
    expect(app.quotes.all(), isEmpty);
    expect(find.textContaining('Do usunięcia'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('wybór klienta w protokole i wycenie, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.clients.save(Client(name: 'Adam'));
    app.clients.save(Client(name: 'Barbara'));
    app.quotes.save(Quote(title: 'Kuchnia'));
    Finder inDialog(Finder f) =>
        find.descendant(of: find.byType(Dialog), matching: f);

    await t.pumpWidget(ObwodApp(app));
    await t.tap(find.textContaining('Kuchnia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Wybierz klienta'));
    await t.pumpAndSettle();
    await t.enterText(inDialog(find.byType(TextField)), 'barb');
    await t.pumpAndSettle();
    expect(find.text('Adam'), findsNothing);
    await t.tap(find.text('Barbara'));
    await t.pumpAndSettle();
    expect(app.quotes.all().single.clientId, isNotNull);
    await t.tap(find.text('Barbara'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bez klienta'));
    await t.pumpAndSettle();
    expect(app.quotes.all().single.clientId, isNull);
    await t.pageBack();
    await t.pumpAndSettle();

    await t.tap(find.text('Protokoły'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nowy protokół'));
    await t.pumpAndSettle();
    await t.tap(find.text('Wybierz klienta'));
    await t.pumpAndSettle();
    await t.enterText(inDialog(find.byType(TextField)), 'Celina');
    await t.tap(find.text('Nowy klient'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    final added = app.clients.all().singleWhere((c) => c.name == 'Celina');
    expect(app.protocols.all().single.clientId, added.id);
    expect(t.takeException(), isNull);
  });

  testWidgets('rozdzielnica i protokół z niej, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final client = Client(name: 'Adam');
    app.clients.save(client);

    await t.pumpWidget(ObwodApp(app));
    await t.tap(find.text('Klienci'));
    await t.pumpAndSettle();
    await t.tap(find.text('Adam'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nowa rozdzielnica'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj aparat'));
    await t.pumpAndSettle();
    // różnicówka bez typu nie przejdzie
    await t.tap(find.widgetWithText(ChoiceChip, 'RCD'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zapisz i następny'));
    await t.pumpAndSettle();
    expect(find.text('Wybierz prąd różnicowy i typ RCD.'), findsOneWidget);
    for (final label in ['30 mA', 'A']) {
      final chip = find.widgetWithText(ChoiceChip, label);
      await t.ensureVisible(chip);
      await t.tap(chip);
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Zapisz i następny'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();

    final board = app.boards.ofClient(client.id).single;
    expect(board.labels.values, ['RCD1', 'F1']);
    expect(board.devices.last.rcdId, board.devices.first.id);
    await t.scrollUntilVisible(
      find.text('Nowy protokół z tymi obwodami'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await t.tap(find.text('Nowy protokół z tymi obwodami'));
    await t.pumpAndSettle();
    final circuit = app.protocols.all().single.circuits.single;
    expect(
      (circuit.symbol, circuit.amps, circuit.rcdMa, circuit.rcdType),
      ('F1', 16, 30, 'A'),
    );
    expect(board.circuits({circuit.id}), isEmpty);
    expect(t.takeException(), isNull);
  });

  test('przewód od biegunów i stara instalacja z PEN', () {
    expect(fitCable('3×2,5', 3, false), '5×2,5');
    expect(fitCable('5×4 Al', 1, true), '2×4 Al');
    expect(fitCable('YDYp własny', 3, false), 'YDYp własny');
    final old = Device(maker: 'Fael', model: 'S191', pen: true, cable: '2×2,5');
    final board = Board(
      clientId: 'x',
      name: 'RG',
      devices: [
        Device(id: 'r', kind: 'rcd'),
        old,
      ],
    );
    final next = board.next(0);
    expect((next.maker, next.pen, next.rcdId), ('Fael', true, null));
    final circuit = board.circuits({}).single;
    expect((circuit.breaker, circuit.pen), ('Fael S191', true));
    expect(isolationPairs(1, 'TN-C-S', pen: circuit.pen), ['L-PEN']);
    expect(isolationPairs(1, 'TN-C-S'), ['L-N', 'L-PE', 'N-PE']);
    final spd = Device(kind: 'spd', poles: 4, spdClass: 'T1+T2', amps: 16);
    expect(Device.fromJson(spd.toJson()).spec, '4P · klasa T1+T2 (B+C)');
  });

  test('podpis traci ważność po zmianie protokołu', () {
    final p = Protocol(
      title: 'Dom',
      circuits: [Circuit(name: 'Kuchnia')],
    );
    p.signature = Signature('Jan', 0, p.fingerprint, [
      [1, 2, 30, 40],
    ]).encode();
    expect(p.signed?.name, 'Jan');
    expect(p.signed!.svg, contains('M1 2L30 40'));
    p.circuits.first.zs = 0.5;
    expect(p.signed, isNull);
    // nowe puste pole z przyszłej wersji nie unieważnia podpisu
    expect(
      Signature.fingerprint({'a': 1}),
      Signature.fingerprint({'a': 1, 'b': '', 'c': null, 'd': false}),
    );
  });

  testWidgets('podpis na ekranie 360', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: SignatureScreen(name: '', print: 'x', statement: 'Odbiór'),
      ),
    );
    FilledButton button() => t.widget(find.byType(FilledButton));
    await t.enterText(find.byType(TextField), 'Jan');
    await t.tap(find.byKey(const Key('pole podpisu')));
    await t.pump();
    expect(button().onPressed, isNull);
    final pad = await t.startGesture(
      t.getCenter(find.byKey(const Key('pole podpisu'))),
    );
    for (var i = 0; i < 12; i++) {
      await pad.moveBy(const Offset(5, 1));
    }
    await pad.up();
    await t.pump();
    expect(button().onPressed, isNotNull);
  });

  testWidgets('podpis poziomo ma duże pole', (t) async {
    t.view.physicalSize = const Size(800, 340);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: SignatureScreen(name: 'Jan', print: 'x', statement: 'Odbiór'),
      ),
    );
    final size = t.getSize(find.byKey(const Key('pole podpisu')));
    expect(size.width, greaterThan(440));
    expect(size.height, greaterThan(220));
  });

  test('naklejka rozdzielnicy w PDF i tekst do kodu QR', () async {
    final board = Board(
      clientId: 'x',
      name: 'RG',
      devices: [
        Device(id: 'r', kind: 'rcd', amps: 40, rcdMa: 30, rcdType: 'A'),
        Device(amps: 16, name: 'Gniazda łazienka', rcdId: 'r'),
      ],
    );
    expect(
      labelText(board, company: 'Firma', date: '27.12.2026'),
      'Rozdzielnica RG, 27.12.2026\nFirma\nRCD1\nF1 B16 Gniazda łazienka (RCD1)',
    );
    ByteData font(String n) =>
        ByteData.sublistView(File('assets/fonts/$n.ttf').readAsBytesSync());
    for (final format in labelFormats.values) {
      final pdf = await buildLabelPdf(
        board: board,
        format: format,
        company: 'Firma',
        regular: font('DejaVuSans'),
        bold: font('DejaVuSans-Bold'),
      );
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    }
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
