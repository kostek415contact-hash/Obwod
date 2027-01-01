import 'package:flutter/services.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/sync/data/documents.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/jobs/ui/job_editor.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/stock/data/restock.dart';
import 'package:obwod/modules/stock/data/stock.dart';

import 'package:obwod/app/databases.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';
import 'package:obwod/modules/payments/ui/payments_section.dart';
import 'package:obwod/modules/payments/data/payments.dart';
import 'package:obwod/modules/clients/ui/contact.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';
import 'package:obwod/modules/protocols/data/sonel.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:obwod/modules/boards/pdf/label_pdf.dart';
import 'package:obwod/modules/protocols/data/signature.dart';
import 'package:obwod/modules/protocols/ui/signature.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/shopping/data/shopping.dart';
import 'package:obwod/modules/pricelist/data/markup.dart';
import 'package:obwod/modules/photos/ui/photos_screen.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/users/ui/users_screen.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

import 'support/nav.dart';

import 'support/fake_server.dart';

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
      await openModule(t, 'Wyceny');
      await t.pumpAndSettle();
      await t.tap(find.text('Nowa wycena'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj z cennika'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Punkt gniazdowy'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Gotowe'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byTooltip('Więcej').first);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Więcej').first);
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
        await openModule(t, 'Ustawienia');
        expect(t.takeException(), isNull);
        for (final label in [
          'Wyceny',
          'Cennik',
          'Protokoły',
          'Zakupy',
          'Klienci',
        ]) {
          await openModule(t, label);
          expect(t.takeException(), isNull);
        }
        await t.tap(find.text('Dodaj klienta'));
        await t.pumpAndSettle();
        final name = find.widgetWithText(TextField, 'Imię i nazwisko');
        await t.enterText(name, 'Jan');
        await t.tap(find.text('Zapisz'));
        await t.pumpAndSettle();
        expect(name, findsNothing);
      },
    );
  }

  testWidgets('zakupy: ręczne dodanie i odhaczenie, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Zakupy');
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

  testWidgets('cennik: brutto liczy netto, „dodaj następną” zostawia okno', (
    t,
  ) async {
    for (final width in [360.0, 1200.0]) {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      await t.pumpWidget(ObwodApp(app, key: UniqueKey()));
      await openModule(t, 'Cennik');
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj pozycję'));
      await t.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(SheetFrame),
        matching: find.byType(TextField),
      );
      await t.enterText(fields.at(0), 'Punkt');
      await t.tap(find.widgetWithText(ChoiceChip, 'kpl.'));
      await t.enterText(fields.at(2), '123');
      await t.tap(find.text('Zapisz i dodaj następną'));
      await t.pumpAndSettle();
      final item = app.prices.all().single;
      expect((item.name, item.price, item.unit), ('Punkt', 10000, 'kpl.'));
      expect(find.text('Nowa usługa'), findsOneWidget);
      expect(t.widget<TextField>(fields.at(0)).controller!.text, '');
      await t.tap(find.text('Anuluj'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('klient: żadne pole nie jest wymagane, zapis otwiera kartę', (
    t,
  ) async {
    for (final width in [360.0, 1280.0]) {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      await t.pumpWidget(ObwodApp(app, key: UniqueKey()));
      await openModule(t, 'Klienci');
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj klienta'));
      await t.pumpAndSettle();
      await t.tap(find.text('Zapisz'));
      await t.pumpAndSettle();
      expect(app.clients.all(), isEmpty);
      await t.enterText(
        find.widgetWithText(TextField, 'Miejscowość'),
        'Miasto',
      );
      await t.tap(find.text('Zapisz i otwórz kartę'));
      await t.pumpAndSettle();
      expect(app.clients.all().single.fullAddress, 'Miasto');
      expect(find.text(Client.noName), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  test('godzina i kod pocztowy z klawiatury liczbowej, adres na wsi', () {
    String typed(List<TextInputFormatter> f, String keys) {
      var value = TextEditingValue.empty;
      for (final k in keys.split('')) {
        var next = TextEditingValue(text: value.text + k);
        for (final one in f) {
          next = one.formatEditUpdate(value, next);
        }
        value = next;
      }
      return value.text;
    }

    expect(typed(timeInput, '1518'), '15:18');
    expect(typed(timeInput, '915'), '9:15');
    expect(typed(timeInput, '8:30'), '8:30');
    expect(typed(zipInput, '00123'), '00-123');
    expect(
      Client(address: '57', zip: '00.000', city: 'Wieś').fullAddress,
      'Wieś 57, 00-000 Wieś',
    );
    expect(
      Client(address: 'Polna 3', city: 'Miasto').fullAddress,
      'Polna 3, Miasto',
    );
  });

  test('klient: nowe pola przechodzą przez dokument synchronizacji', () {
    final a = openDatabase(null), b = openDatabase(null);
    final client = Client(
      name: 'Firma Testowa',
      email: 'jan@example.com',
      zip: '00-000',
      city: 'Miasto',
      notes: 'kod do bramy',
      company: true,
    );
    ClientRepo(a).save(client);
    writeDoc(b, 'client', client.id, readDocs(a, 'client')[client.id]!);
    final got = ClientRepo(b).all().single;
    expect(
      (got.email, got.zip, got.city, got.notes, got.company),
      ('jan@example.com', '00-000', 'Miasto', 'kod do bramy', true),
    );
    // stary wpis bez nowych pól wygląda tak jak dawniej
    final old = Client(name: 'Adam');
    ClientRepo(a).save(old);
    expect(readDocs(a, 'client')[old.id]!.data.keys, [
      'name',
      'phone',
      'address',
    ]);
  });

  testWidgets('zlecenie: opis trafia do karty klienta; pole bez liter', (
    t,
  ) async {
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final client = Client(name: 'Testowy');
    app.clients.save(client);
    final job = Job(title: 'Montaż', day: dayStart(DateTime.now()))
      ..clientId = client.id;
    await t.pumpWidget(MaterialApp(home: JobEditor(app, job)));
    await t.enterText(
      find.widgetWithText(TextField, 'Opis wykonanej pracy'),
      'Zrobione dwa punkty',
    );
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(app.visits.ofClient(client.id).single.text, 'Zrobione dwa punkty');

    await t.pumpWidget(ObwodApp(app, key: UniqueKey()));
    await openModule(t, 'Klienci');
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj klienta'));
    await t.pumpAndSettle();
    final phone = find.widgetWithText(TextField, 'Telefon');
    await t.enterText(phone, '600abc100200');
    expect(t.widget<TextField>(phone).controller!.text, '600100200');
    expect(t.takeException(), isNull);
  });

  testWidgets('cennik: narzut liczy cenę, a z cennika widać ilość', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Cennik');
    await t.pumpAndSettle();
    await t.tap(find.text('Materiały'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj pozycję'));
    await t.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(SheetFrame),
      matching: find.byType(TextField),
    );
    // jednostki to przyciski; pola: nazwa, zakup, narzut, netto, brutto, kod
    await t.enterText(fields.at(0), 'Puszka');
    await t.enterText(fields.at(1), '10');
    await t.enterText(fields.at(2), '25');
    expect(t.widget<TextField>(fields.at(4)).controller!.text, '15.38');
    await t.enterText(fields.at(5), '5901234123457');
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    final item = app.prices.byCode('5901234123457')!;
    expect((item.buyPrice, item.price, item.unit), (1000, 1250, 'szt.'));
    expect(app.settings.get('markup'), '25');

    await openModule(t, 'Zakupy');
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
    await openModule(t, 'Klienci');
    await t.pumpAndSettle();
    await t.tap(find.text('Adam'));
    await t.pumpAndSettle();
    await t.tap(find.text('Opis pracy'));
    await t.pumpAndSettle();
    await t.enterText(
      find.descendant(
        of: find.byType(SheetFrame),
        matching: find.byType(TextField),
      ),
      'Wymiana gniazdek',
    );
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(find.text('Wymiana gniazdek'), findsOneWidget);
    await t.tap(find.text('Materiały'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Pozycji: 1'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await t.drag(find.byType(Scrollable).last, const Offset(0, 2000));
    await t.pumpAndSettle();
    await t.tap(find.text('Instalacja'));
    await t.pumpAndSettle();
    await newProtocol(t);
    await t.pumpAndSettle();
    expect(find.text('Protokół'), findsWidgets);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Materiały'));
    await t.pumpAndSettle();
    await openModule(t, 'Zakupy');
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
    await openModule(t, 'Wyceny');
    await t.pumpAndSettle();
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
        find.descendant(of: find.byType(SheetFrame), matching: f);

    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Wyceny');
    await t.pumpAndSettle();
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

    await openModule(t, 'Protokoły');
    await t.pumpAndSettle();
    await newProtocol(t);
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
    await openModule(t, 'Klienci');
    await t.pumpAndSettle();
    await t.tap(find.text('Adam'));
    await t.pumpAndSettle();
    await t.tap(find.text('Instalacja'));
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
    expect((circuit.breakerProduct, circuit.pen), ('Fael S191', true));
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

  test('import z miernika: jedna komórka to jeden obwód', () {
    final dir = Directory.systemTemp.createTempSync('obwod');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/a.val6';
    final db = sqlite3.open(path);
    const head = 'MIE_Lp INTEGER, MIE_Bank INTEGER, MIE_Cell INTEGER';
    db.execute('CREATE TABLE METERS(MIE_TextName TEXT)');
    db.execute("INSERT INTO METERS VALUES('MPI-520 (SN: ---)')");
    db.execute(
      'CREATE TABLE ZLPERCD($head, MIE_ZLPERCD_ZLPE TEXT, MIE_ZLPERCD_TIME TEXT)',
    );
    db.execute(
      "INSERT INTO ZLPERCD VALUES(1,1,1,'0.82 Ω','03.03.2025 11:01:00')",
    );
    db.execute(
      'CREATE TABLE RCD($head, MIE_RCD_IDN TEXT, MIE_RCD_TYPE TEXT, '
      'MIE_RCD_ta1xSINplus TEXT, MIE_RCD_ta5xSINplus TEXT, '
      'MIE_RCD_IaSINplus TEXT, MIE_RCD_UB TEXT, MIE_RCD_TIME TEXT)',
    );
    db.execute(
      "INSERT INTO RCD VALUES(2,1,1,'30 mA','[ ]','19 ms','8 ms','24.4 mA',"
      "'0.0 V','03.03.2025 13:00:00')",
    );
    db.execute(
      'CREATE TABLE RISO_UNISCHOKO($head, MIE_AUTOISO_RLN_RISO TEXT, '
      'MIE_AUTOISO_RLPE_RISO TEXT, MIE_AUTOISO_RNPE_RISO TEXT, '
      'MIE_AUTOISO_RLN_UISO TEXT, MIE_RISO_TIME TEXT)',
    );
    db.execute(
      "INSERT INTO RISO_UNISCHOKO VALUES(3,1,2,'581 MΩ','>2.00 GΩ','1.66 GΩ',"
      "'526 V','03.03.2025 13:49:00')",
    );
    db.close();

    final data = readSonel(path);
    // pętla, RCD z tej samej komórki i izolacja z drugiej
    expect(data.circuits.length, 3);
    expect(data.measuredAt, DateTime(2025, 3, 3, 11, 1));
    final a = data.circuits.first;
    expect((a.zs, a.rcdMa, a.rcdShared, a.rcdTime), (0.82, 30, true, null));
    final r = data.circuits[1];
    expect(
      (r.zs, r.rcdMa, r.rcdTime, r.rcdTrip, r.rcdType),
      (null, 30, 19.0, 24.4, ''),
    );
    expect(r.note, 'RCD przy 5×IΔn: 8 ms');
    final b = data.circuits.last;
    expect(b.iso, {'L-N': '581', 'L-PE': '>2000', 'N-PE': '1660'});
    expect(b.testVoltage, 500);
    expect(readSonel(path).circuits.first.id, a.id);

    final other = File('${dir.path}/b.val6')..writeAsStringSync('nie baza');
    expect(() => readSonel(other.path), throwsFormatException);
  });

  test('przypomnienia: liczy się najnowszy protokół pod adresem', () {
    Protocol p(int at, String next, [String place = 'Dom']) =>
        Protocol(clientId: 'k', place: place, createdAt: at, nextDate: next);
    final today = DateTime(2026, 12, 27);
    expect(parseDay('31.02.2027'), isNull);
    expect(parseDay('2027-01-05'), DateTime(2027, 1, 5));
    final list = reminders([
      p(1, '01.01.2026'),
      p(2, '05.01.2027'),
      p(3, '20.12.2026', 'Garaż'),
      p(4, '01.01.2031', 'Biuro'),
    ], today: today);
    expect(list.map((r) => r.days), [-7, 9]);
  });

  test('bazy: osobne dane, główna, serwer i usuwanie', () async {
    final dir = Directory.systemTemp.createTempSync('obwod-bazy');
    final all = Databases(dir.path);
    addTearDown(() {
      all.close();
      dir.deleteSync(recursive: true);
    });
    all.current.prices.save(PriceItem(name: 'Punkt', price: 100));
    all.current.settings.set('company', 'Firma');
    final test = all.create('Próby', copy: true);
    all.select(test.id);
    expect(all.isTest, isTrue);
    expect(all.current.prices.all().single.name, 'Punkt');
    expect(all.current.settings.get('company'), 'Firma');
    all.current.clients.save(Client(name: 'Próbny'));
    all.select('');
    expect(all.current.clients.all(), isEmpty);

    // główna i testowa nie mogą dzielić serwera
    all.current.settings.set('sync.server', 'http://192.168.1.5:8090');
    expect(all.sharedServer(test.id, 'http://192.168.1.5:8090'), 'Główna');
    expect(all.sharedServer(test.id, 'http://192.168.1.6:8090'), isNull);
    expect(all.setMain(test.id), isNull);
    expect(all.isTest, isTrue);
    expect(all.canRemove(test.id), isFalse);
    expect(all.setMain(''), isNull);

    // po ponownym uruchomieniu wszystko zostaje
    final again = Databases(dir.path);
    addTearDown(again.close);
    expect(again.list.map((e) => e.name), ['Główna', 'Próby']);
    expect(again.open(test.id).clients.all().single.name, 'Próbny');
    again.close();
    all.remove(test.id);
    expect(all.list.length, 1);
    expect(Directory(all.directory(test.id)).existsSync(), isFalse);
  });

  testWidgets('bazy: przełączenie i pasek, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('obwod-bazy');
    final all = Databases(dir.path);
    all.current.settings.set('welcomed', '1');
    await t.pumpWidget(ObwodRoot(all));
    await t.pumpAndSettle();
    expect(find.textContaining('Baza główna'), findsNothing);
    await t.tap(find.text('Baza').first);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Zarządzaj bazami'));
    await t.tap(find.text('Zarządzaj bazami'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nowa baza'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(find.textContaining('Baza główna · Główna'), findsOneWidget);
    await t.tap(find.text('Włącz'));
    await t.pumpAndSettle();
    expect(find.text('Pracujesz na bazie testowej'), findsOneWidget);
    await t.tap(find.text('Zamknij'));
    await t.pumpAndSettle();
    expect(find.text('UWAGA: baza TESTOWA · Testowa'), findsOneWidget);
    expect(find.text('Zlecenia'), findsWidgets);
    expect(t.takeException(), isNull);
    // przed usunięciem katalogu baza musi być zamknięta (Windows)
    await t.pumpWidget(const SizedBox());
    all.close();
    dir.deleteSync(recursive: true);
  });

  test('magazyn: stan, rezerwacja, wydanie i przeliczenie', () {
    final a = AppData(openDatabase(null), '.');
    final item = PriceItem(name: 'Przewód', unit: 'm', kind: ItemKind.material);
    a.prices.save(item);
    a.stock.add(item, MoveKind.receive, 100000);
    final quote = Quote(
      clientId: 'k',
      lines: [
        QuoteLine.fromItem(item)..qty = 30000,
        QuoteLine(
          kind: ItemKind.material,
          name: 'Spoza cennika',
          unit: 'm',
          price: 1,
        ),
      ],
    );
    final first = a.stock.reserveQuote(quote, a.prices.all());
    a.stock.reserveQuote(quote, a.prices.all()); // bez dubla
    expect(first.done, 1);
    expect(first.unknown, ['Spoza cennika']);
    expect(a.stock.level(item.id).available, 70000);
    a.stock.add(item, MoveKind.issue, 40000, clientId: 'k');
    expect(a.stock.level(item.id).stock, 60000);
    expect(a.stock.level(item.id).reserved, 0);
    a.stock.count(item, 55000);
    expect(a.stock.level(item.id).stock, 55000);

    // cofnięcie rezerwacji i ponowna rezerwacja z wyceny
    final other = Quote(
      clientId: 'm',
      lines: [QuoteLine.fromItem(item)..qty = 10000],
    );
    a.stock.reserveQuote(other, a.prices.all());
    a.stock.cancel(item.id, 'm', 4000);
    expect(a.stock.level(item.id).reserved, 6000);
    a.stock.cancel(item.id, 'm', 999000);
    expect(a.stock.level(item.id).reserved, 0);
    a.stock.reserveQuote(other, a.prices.all());
    expect(a.stock.level(item.id).reserved, 10000);

    // minimum w magazynie: brak = minimum - wolne - to, co już na liście
    final free = a.stock.level(item.id).available;
    item.minQty = free + 5000;
    a.prices.save(item);
    expect(
      a.prices.all().firstWhere((i) => i.id == item.id).minQty,
      free + 5000,
    );
    int missing() =>
        shortages(a)
            .where((s) => s.item.id == item.id)
            .fold(0, (sum, s) => sum + s.missing);
    expect(missing(), 5000);
    a.shopping.add(ShopItem(name: item.name, unit: item.unit, qty: 2000));
    expect(missing(), 3000);
  });

  testWidgets('zakupy: brak na magazynie i przyjęcie kupionego, 360', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final item = PriceItem(
      name: 'Puszka podtynkowa 60 mm głęboka',
      kind: ItemKind.material,
      minQty: 10000,
    );
    app.prices.save(item);
    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Zakupy');
    await t.pumpAndSettle();
    await t.tap(find.text('Trzeba dokupić: 1'));
    await t.pumpAndSettle();
    await t.tap(find.text('Na listę'));
    await t.pumpAndSettle();
    expect(find.text('Trzeba dokupić: 1'), findsNothing);
    expect(find.textContaining('na stanie 0'), findsOneWidget);
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Kupione przenieś do historii'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tak'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tak'));
    await t.pumpAndSettle();
    expect(app.stock.level(item.id).stock, 10000);
    expect(find.text('Lista jest pusta.'), findsOneWidget);
  });

  testWidgets('magazyn: przyjęcie z ekranu, 360', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.prices.save(PriceItem(name: 'Puszka', kind: ItemKind.material));
    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Zakupy');
    await t.pumpAndSettle();
    await t.tap(find.text('Magazyn'));
    await t.pumpAndSettle();
    await t.tap(find.text('Puszka'));
    await t.pumpAndSettle();
    await t.tap(find.text('Przyjmij'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '12');
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(find.text('stan 12 szt.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('godzina zlecenia', () {
    expect(parseTime(''), '');
    expect(parseTime('8'), '08:00');
    expect(parseTime('14.30'), '14:30');
    expect(parseTime('24:00'), isNull);
    expect(parseTime('rano'), isNull);
  });

  test('telefon, mapa i saldo wyceny', () {
    expect(phoneUri('600 100-200, 601')?.toString(), 'tel:600100200');
    expect(phoneUri('brak'), isNull);
    for (final good in [
      '',
      '600 100 200',
      '+48 600-100-200',
      '0048600100200',
      '(67) 262 00 00, 600100200',
      '+49 30 1234567',
    ]) {
      expect(phoneError(good), isNull, reason: good);
    }
    for (final bad in [
      '60010020',
      '6001002000',
      '+48 600 100',
      '600100200 dom',
      ',',
    ]) {
      expect(phoneError(bad), isNotNull, reason: bad);
    }
    expect(mapUri('Rynek 1, Ą', mobile: true).scheme, 'geo');
    expect(mapUri('Rynek 1', mobile: false).host, 'www.google.com');
    expect(balance(1000, 1000), contains('w całości'));
    expect(balance(1000, 400), contains('zostało 6,00 zł'));
    final a = AppData(openDatabase(null), '.');
    a.payments.save(Payment(quoteId: 'q', day: 0, amount: 500));
    expect(a.payments.paid('q'), 500);
    a.payments.delete(a.payments.ofQuote('q').single.id);
    expect(a.payments.paid('q'), 0);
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
      'ROZDZIELNICA RG\nStan na 27.12.2026\nElektryk: Firma\n\n'
      'RÓŻNICÓWKA RCD1, 40 A, 30 mA, typ A\n'
      '• F1 Gniazda łazienka (B16)',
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
    await t.tap(find.text('Konto'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(OutlinedButton, 'Zaloguj'));
    await t.pumpAndSettle();
    expect(find.text('Zaloguj'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('okno nowego konta, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // ten test łączy się z atrapą serwera, więc potrzebuje prawdziwej sieci
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
    final fake = FakeServer();
    final app = AppData(openDatabase(null), '.');
    await t.runAsync(() async {
      await fake.start();
      await app.sync.login(fake.url, 'owner@test.pl', 'test-haslo-12345');
    });
    addTearDown(() => fake.http.close(force: true));
    // bez pumpAndSettle: kręciołek czekania przewinąłby zegar testu
    // aż do limitu czasu zapytania
    Future<void> wait() async {
      for (var i = 0; i < 8; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(MaterialApp(home: UsersScreen(app)));
    await wait();
    await t.tap(find.text('Grupy uprawnień'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Dodaj gotowe'));
    await wait();
    await wait();
    // trzecia grupa może być pod krawędzią ekranu, więc pytamy serwer
    expect(fake.groups.map((g) => g['name']), contains('Monter'));
    await t.tap(find.text('Pracownicy'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dodaj pracownika'));
    await t.pumpAndSettle();
    expect(find.text('Nowe konto'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Uprawnienia tej osoby'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sprawdzający'), findsOneWidget);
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
      await openModule(t, 'Protokoły');
      await t.pumpAndSettle();
      await newProtocol(t);
      await t.pumpAndSettle();
      // nowy protokół otwiera się na danych, punkty są w drugiej zakładce
      await t.ensureVisible(protocolStep('Pomiary'));
      await t.pumpAndSettle();
      await t.tap(protocolStep('Pomiary'));
      await t.pumpAndSettle();
      await t.tap(find.text('Punkt'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Jeden punkt: wszystkie pola'));
      await t.pumpAndSettle();
      await t.tap(find.text('Jeden punkt: wszystkie pola'));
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
      // najpierw koniec przewijania do pola z kursorem, potem do przycisku
      await t.pumpAndSettle();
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

  for (final size in [const Size(360, 640), const Size(1280, 800)]) {
    testWidgets('pierwsze uruchomienie, dane do protokołów, ustawienia '
        '${size.width.toInt()}', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final dir = Directory.systemTemp.createTempSync('obwod-start');
      final all = Databases(dir.path);
      await t.pumpWidget(ObwodRoot(all));
      await t.pumpAndSettle();
      expect(find.text('Zaloguj'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Pracuj bez serwera'));
      await t.tap(find.text('Pracuj bez serwera'));
      await t.pumpAndSettle();
      expect(all.current.settings.get('welcomed'), '1');
      expect(t.takeException(), isNull);
      await openModule(t, 'Protokoły');
      await t.tap(find.text('Dane do protokołów'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      for (final (i, letter, name) in const [
        (0, 'E', 'Jan Testowy'),
        (1, 'D', 'Anna Przykład'),
      ]) {
        final add = find.text('Dodaj osobę').at(i);
        await t.ensureVisible(add);
        await t.tap(add);
        await t.pumpAndSettle();
        await t.enterText(
          find.widgetWithText(TextField, 'Imię i nazwisko ($letter)'),
          name,
        );
        await t.tap(find.text('Zapisz'));
        await t.pumpAndSettle();
      }
      final protocol = blankProtocol(all.current);
      expect(protocol.inspector, 'Jan Testowy');
      expect(protocol.supervisor, 'Anna Przykład');
      await openModule(t, 'Ustawienia');
      expect(find.text('Bazy danych'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      all.close();
      dir.deleteSync(recursive: true);
    });
  }
}
