import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/database.dart';
import 'package:obwod/modules/clients/clients.dart';
import 'package:obwod/modules/pricelist/pricelist.dart';
import 'package:obwod/modules/quotes/quotes.dart';
import 'package:obwod/modules/shopping/shopping.dart';
import 'package:obwod/modules/protocols/protocols.dart';
import 'package:obwod/modules/sync/api.dart';
import 'package:obwod/modules/sync/auto_sync.dart';
import 'package:obwod/modules/sync/sync.dart';
import 'package:obwod/modules/users/users.dart';

import 'support/fake_server.dart';

/// Bez zmiennej OBWOD_TEST_SERVER testy używają atrapy. W GitHub Actions
/// wskazuje ona prawdziwy PocketBase ze świeżą bazą i trzema kontami.
void main() {
  test('adres serwera', () {
    expect(
      normalizeServer(' 192.168.1.50:8090/_/ '),
      'http://192.168.1.50:8090',
    );
    expect(
      normalizeServer('https://dom.example.com'),
      'https://dom.example.com',
    );
    expect(() => normalizeServer('http://example.com'), throwsFormatException);
    expect(() => normalizeServer('172.32.0.1'), throwsFormatException);
  });

  test('lista zakupów: z wyceny, scalanie i synchronizacja', () async {
    final fake = FakeServer();
    await fake.start();
    addTearDown(() => fake.http.close(force: true));
    Future<AppData> device() async {
      final dir = await Directory.systemTemp.createTemp('obwod-test');
      addTearDown(() => dir.delete(recursive: true));
      final app = AppData(openDatabase(null), dir.path);
      await app.sync.login(fake.url, 'owner@test.pl', 'test-haslo-123');
      return app;
    }

    final a = await device();
    final quote = Quote(title: 'Test')
      ..lines.add(
        QuoteLine.fromItem(
          PriceItem(
            name: 'Przewód',
            price: 500,
            unit: 'm',
            kind: ItemKind.material,
          ),
        )..qty = 25000,
      );
    expect(a.shopping.addQuote(quote), 1);
    a.shopping.save(a.shopping.all().single..done = true);
    quote.lines.single.qty = 30000;
    a.shopping.addQuote(quote); // bez dubla, stan "kupione" zostaje
    expect(a.shopping.all().single.qty, 30000);
    expect(a.shopping.all().single.done, isTrue);
    for (var i = 0; i < 12; i++) {
      a.shopping.add(ShopItem(name: 'Puszka $i'));
    }
    a.shopping.add(ShopItem(name: 'puszka 0', qty: 2000));
    expect(a.shopping.all().length, 13);
    await a.sync.run();

    final b = await device();
    await b.sync.run();
    expect(b.shopping.all().length, 13);
    for (final i in b.shopping.all()) {
      b.shopping.delete(i.id);
    }
    // czyszczenie listy nie wymaga potwierdzenia mimo progu usunięć
    expect((await b.sync.run())!.held, 0);
    expect((await a.sync.run())!.held, 0);
    expect(a.shopping.all(), isEmpty);
  });

  test('synchronizacja, konflikty i role', () async {
    var url = Platform.environment['OBWOD_TEST_SERVER'];
    if (url == null) {
      final fake = FakeServer();
      await fake.start();
      addTearDown(() => fake.http.close(force: true));
      url = fake.url;
    }
    Future<AppData> device(String who) async {
      final dir = await Directory.systemTemp.createTemp('obwod-test');
      addTearDown(() => dir.delete(recursive: true));
      final app = AppData(openDatabase(null), dir.path);
      await app.sync.login(url!, '$who@test.pl', 'test-haslo-123');
      return app;
    }

    // właściciel wysyła, drugie urządzenie pobiera
    final a = await device('owner');
    final client = Client(name: 'Jan Testowy');
    a.clients.save(client);
    final price = PriceItem(name: 'Punkt', price: 10000);
    a.prices.save(price);
    final quote = Quote(clientId: client.id, title: 'Test', discountPercent: 10)
      ..lines.add(QuoteLine.fromItem(price));
    a.quotes.save(quote);
    a.settings.set('company', 'Firma testowa');
    expect((await a.sync.run())!.sent, 4);
    expect((await a.sync.run())!.sent, 0);

    final b = await device('owner');
    expect((await b.sync.run())!.received, 4);
    expect(b.quotes.all().single.gross, quote.gross);
    expect(b.settings.get('company'), 'Firma testowa');
    final idle = (await b.sync.run())!;
    expect([idle.sent, idle.received, idle.conflicts], [0, 0, 0]);

    // konflikt: obowiązuje serwer, moja wersja do przywrócenia
    a.clients.save(Client(id: client.id, name: 'Wersja A'));
    b.clients.save(Client(id: client.id, name: 'Wersja B'));
    await a.sync.run();
    expect((await b.sync.run())!.conflicts, 1);
    expect(b.clients.all().single.name, 'Wersja A');
    b.sync.restore(b.sync.conflicts().single);
    expect((await b.sync.run())!.sent, 1);
    await a.sync.run();
    expect(a.clients.all().single.name, 'Wersja B');

    // pracownik: nie zmieni cennika ani niczego nie usunie
    final w = await device('worker');
    await w.sync.run();
    w.prices.save(PriceItem(id: price.id, name: 'Punkt', price: 1));
    await w.sync.run();
    expect(w.prices.all().single.price, 10000);
    expect(w.sync.conflicts().first.reason, 'brak uprawnień');
    w.quotes.delete(quote.id);
    await w.sync.run();
    expect(w.quotes.all(), hasLength(1));
    w.clients.save(Client(name: 'Od pracownika'));
    expect((await w.sync.run())!.sent, 1);

    // podgląd: nic nie wyśle
    final v = await device('viewer');
    await v.sync.run();
    v.clients.save(Client(name: 'Od widza'));
    final r = (await v.sync.run())!;
    expect([r.sent, r.skipped], [0, 1]);

    // konta zakłada właściciel, pracownik nie może
    expect(a.sync.managesUsers, isTrue);
    final repo = UserRepo(a.sync.api);
    final before = (await repo.all()).length;
    await repo.save(User(email: 'nowy@test.pl'), password: 'test-haslo-123');
    expect(await repo.all(), hasLength(before + 1));
    final n = await device('nowy');
    await expectLater(
      UserRepo(n.sync.api)
          .save(User(email: 'x@test.pl'), password: 'abcdefgh1'),
      throwsA(isA<ApiException>()),
    );
    expect(await UserRepo(n.sync.api).all(), hasLength(1));

    // uprawnienia włączone przez właściciela działają od razu
    final added = (await repo.all()).firstWhere(
      (u) => u.email == 'nowy@test.pl',
    );
    await repo.save(User(id: added.id, canPrices: true, canDelete: true));
    await n.sync.run();
    n.prices.save(PriceItem(id: price.id, name: 'Punkt', price: 12000));
    n.clients.delete(client.id);
    expect((await n.sync.run())!.sent, 2);
    await a.sync.run();
    expect(a.prices.all().single.price, 12000);

    // nikt nie zmieni własnej roli, a usunięte konto traci dostęp
    final self = (await repo.all()).firstWhere(
      (u) => u.email == 'owner@test.pl',
    );
    await expectLater(
      repo.save(User(id: self.id, role: 'viewer')),
      throwsA(isA<ApiException>()),
    );
    await repo.delete(added);
    await expectLater(n.sync.run(), throwsA(isA<ApiException>()));
    expect(n.sync.loggedIn, isFalse);

    // zdjęcie od pracownika: opis i plik docierają do właściciela
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhWpH2wAAAABJRU5ErkJggg==',
    );
    final source = File('${w.directory}/aparat.png')..writeAsBytesSync(png);
    final photo = await w.photos.add(client.id, 'Kuchnia', source.path);
    final up = (await w.sync.run())!;
    expect([up.sent, up.files, up.failedFiles], [1, 1, 0]);
    final down = (await a.sync.run())!;
    expect([down.files, down.failedFiles], [1, 0]);
    expect(a.photos.ofClient(client.id).single.room, 'Kuchnia');
    expect(a.photos.file(photo).readAsBytesSync(), png);
    expect((await a.sync.run())!.files, 0);
    a.photos.delete(photo);
    await a.sync.run();
    await w.sync.run();
    expect(w.photos.file(photo).existsSync(), isFalse);

    // usunięcie przez właściciela dochodzi do innych
    a.quotes.delete(quote.id);
    await a.sync.run();
    await b.sync.run();
    expect(b.quotes.all(), isEmpty);

    // protokół pracownika dociera do właściciela
    w.protocols.save(
      Protocol(title: 'Pomiary', circuits: [Circuit(amps: 16, zs: 1.1)]),
    );
    expect((await w.sync.run())!.sent, 1);
    await a.sync.run();
    expect(a.protocols.all().single.circuits.single.zs, 1.1);

    // masowe usunięcie czeka na potwierdzenie, z obu stron
    final many = [for (var i = 0; i < deleteLimit; i++) Client(name: 'K$i')];
    many.forEach(a.clients.save);
    await a.sync.run();
    await b.sync.run();
    final count = b.clients.all().length;
    for (final c in many) {
      a.clients.delete(c.id);
    }
    final held = (await a.sync.run())!;
    expect([held.held, held.sent], [deleteLimit, 0]);
    expect((await a.sync.run(confirmDeletes: true))!.sent, deleteLimit);
    final incoming = (await b.sync.run())!;
    expect([incoming.held, incoming.received], [deleteLimit, 0]);
    expect(b.clients.all(), hasLength(count));
    // przy otwartej edycji ostrzeżenie zostaje
    expect((await b.sync.run(canApply: () => false))!.held, deleteLimit);
    await b.sync.run(confirmDeletes: true);
    expect(b.clients.all(), hasLength(count - deleteLimit));
    expect(b.sync.backupFiles(), hasLength(1));

    // w trakcie edycji: wysyła, ale niczego lokalnie nie podmienia
    final busy = Client(name: 'Przy edycji');
    a.clients.save(busy);
    b.clients.save(Client(name: 'Z drugiego'));
    await b.sync.run();
    final only = (await a.sync.run(canApply: () => false))!;
    expect([only.sent, only.received, only.deferred], [1, 0, true]);
    expect((await a.sync.run())!.received, 1);

    // zmiana sama trafia na serwer
    final auto = AutoSync(
      a,
      idle: () => true,
      delay: const Duration(milliseconds: 200),
    )..start();
    addTearDown(auto.stop);
    a.clients.save(Client(name: 'Automatycznie'));
    await Future<void>.delayed(const Duration(seconds: 3));
    await b.sync.run();
    expect(b.clients.all().map((c) => c.name), contains('Automatycznie'));
    auto.stop();
    expect(a.sync.hasPending(), isFalse);
  });
}
