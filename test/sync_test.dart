import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/database.dart';
import 'package:obwod/modules/clients/clients.dart';
import 'package:obwod/modules/pricelist/pricelist.dart';
import 'package:obwod/modules/quotes/quotes.dart';
import 'package:obwod/modules/sync/api.dart';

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

  test('synchronizacja, konflikty i role', () async {
    var url = Platform.environment['OBWOD_TEST_SERVER'];
    if (url == null) {
      final fake = FakeServer();
      await fake.start();
      addTearDown(() => fake.http.close(force: true));
      url = fake.url;
    }
    Future<AppData> device(String who) async {
      final app = AppData(openDatabase(null), '.');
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

    // usunięcie przez właściciela dochodzi do innych
    a.quotes.delete(quote.id);
    await a.sync.run();
    await b.sync.run();
    expect(b.quotes.all(), isEmpty);
  });
}
