import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/users/data/access.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:obwod/shell/modules.dart';

import 'support/fake_server.dart';

/// Bez zmiennej OBWOD_TEST_SERVER testy używają atrapy. W GitHub Actions
/// ten sam scenariusz sprawdza reguły prawdziwego PocketBase.
void main() {
  test('poziomy, zależności i zapis uprawnień', () {
    var p = withLevel({}, 'quote', Level.edit);
    expect(p, {'quote.view', 'quote.edit', 'client.view', 'item.view'});
    // bez klientów nie ma wycen
    expect(withLevel(p, 'client', Level.none), {'item.view'});
    expect(decodePerms(encodePerms(p)), p);
    expect(encodePerms({}), ',');
    // konto bez żadnych uprawnień to nie to samo co stare konto
    const none = Access(role: 'worker', perms: ',');
    expect(none.sees('client'), isFalse);
    const old = Access(role: 'worker');
    expect([old.edits('client'), old.edits('item')], [true, false]);
    expect(const Access(role: 'viewer').sees('payment'), isFalse);
    expect(const Access().deletes('payment'), isTrue);
  });

  test('zmiana grupy zachowuje wyjątki osoby', () {
    final before = {'a.view', 'b.view'};
    final own = {'a.view', 'c.view'}; // bez b, z dodanym c
    expect(moveToGroup(own, before, {'a.view', 'b.view', 'd.view'}), {
      'a.view',
      'c.view',
      'd.view',
    });
  });

  test('grupy, ograniczony pracownik i blokada na serwerze', () async {
    var url = Platform.environment['OBWOD_TEST_SERVER'];
    if (url == null) {
      final fake = FakeServer();
      await fake.start();
      addTearDown(() => fake.http.close(force: true));
      url = fake.url;
    }
    Future<AppData> device(String email) async {
      final dir = await Directory.systemTemp.createTemp('obwod-access');
      addTearDown(() => dir.delete(recursive: true));
      final app = AppData(openDatabase(null), dir.path);
      await app.sync.login(url!, email, 'test-haslo-12345');
      return app;
    }

    final owner = await device('owner@test.pl');
    final repo = UserRepo(owner.sync.api);
    final mine = 'monter${DateTime.now().microsecondsSinceEpoch}@test.pl';
    await repo.saveGroup(
      Group(name: mine, perms: withLevel({}, 'client', Level.view)),
    );
    var group = (await repo.groups()).singleWhere((g) => g.name == mine);
    await repo.save(
      User(email: mine, group: group.id, perms: group.perms),
      password: 'test-haslo-12345',
    );
    Future<User> account() async =>
        (await repo.all()).singleWhere((u) => u.email == mine);

    final client = Client(name: 'Uprawnienia');
    final item = PriceItem(name: 'Tajna pozycja', price: 100);
    owner.clients.save(client);
    owner.prices.save(item);
    owner.jobs.save(Job(title: 'Nie moje', day: 1000, worker: 'x@test.pl'));
    await owner.sync.run();

    final worker = await device(mine);
    await worker.sync.run();
    expect(worker.clients.all().map((c) => c.id), contains(client.id));
    expect(worker.prices.all(), isEmpty);
    expect(worker.jobs.all(), isEmpty);
    expect(modules.where((m) => m.shown(worker)).map((m) => m.label), [
      'Dziś',
      'Klienci',
      'Ustawienia',
    ]);
    // sam podgląd: nowy klient nie wychodzi z telefonu
    worker.clients.save(Client(name: 'Niedozwolony'));
    expect((await worker.sync.run())!.sent, 0);

    // zmiana grupy od razu obejmuje członków, a starsze dane dochodzą
    var more = withLevel(group.perms, 'client', Level.edit);
    more = withLevel(more, 'item', Level.view);
    await repo.saveGroup(
      Group(id: group.id, name: mine, perms: more),
      before: group.perms,
    );
    expect((await account()).perms, more);
    await worker.sync.run();
    expect(worker.prices.all().map((i) => i.id), contains(item.id));
    worker.clients.save(Client(name: 'Dozwolony'));
    expect((await worker.sync.run())!.sent, greaterThan(0));
    // edycja bez usuwania
    worker.clients.delete(client.id);
    expect((await worker.sync.run())!.sent, 0);

    await repo.save((await account())..blocked = true);
    await expectLater(worker.sync.run(), throwsA(anything));
    await expectLater(device(mine), throwsA(anything));

    group = (await repo.groups()).singleWhere((g) => g.name == mine);
    await repo.deleteGroup(group);
    expect((await account()).group, '');
    expect((await account()).perms, more);
    await repo.delete(await account());
  });

  test('zatwierdzonego protokołu pracownik nie zmieni', () async {
    var url = Platform.environment['OBWOD_TEST_SERVER'];
    if (url == null) {
      final fake = FakeServer();
      await fake.start();
      addTearDown(() => fake.http.close(force: true));
      url = fake.url;
    }
    Future<AppData> device(String email) async {
      final dir = await Directory.systemTemp.createTemp('obwod-approve');
      addTearDown(() => dir.delete(recursive: true));
      final app = AppData(openDatabase(null), dir.path);
      await app.sync.login(url!, email, 'test-haslo-12345');
      return app;
    }

    final owner = await device('owner@test.pl');
    final repo = UserRepo(owner.sync.api);
    final mail = 'pomiar${DateTime.now().microsecondsSinceEpoch}@test.pl';
    await repo.save(
      User(email: mail, perms: starterGroups()['Pomiarowiec']!),
      password: 'test-haslo-12345',
    );
    final client = Client(name: 'Zatwierdzanie');
    owner.clients.save(client);
    final p = blankProtocol(owner)..clientId = client.id;
    owner.protocols.save(p);
    await owner.sync.run();
    final worker = await device(mail);
    await worker.sync.run();

    // sam sobie nie zatwierdzi
    worker.protocols.save(
      worker.protocols.byId(p.id)!..mark('approved', 'sam'),
    );
    expect((await worker.sync.run())!.sent, 0);
    await owner.sync.run();
    expect(owner.protocols.byId(p.id)!.approved, isFalse);

    owner.protocols.save(owner.protocols.byId(p.id)!..mark('approved', 'Szef'));
    await owner.sync.run();
    await worker.sync.run();
    expect(worker.protocols.byId(p.id)!.approved, isTrue);
    worker.protocols.save(
      worker.protocols.byId(p.id)!
        ..title = 'Po fakcie'
        ..mark('', 'sam'),
    );
    expect((await worker.sync.run())!.sent, 0);
    await owner.sync.run();
    expect(owner.protocols.byId(p.id)!.title, '');
    expect(owner.protocols.byId(p.id)!.approved, isTrue);
    await repo.delete((await repo.all()).singleWhere((u) => u.email == mail));
  });

  test('tylko moi klienci: serwer nie wysyła cudzych', () async {
    var url = Platform.environment['OBWOD_TEST_SERVER'];
    if (url == null) {
      final fake = FakeServer();
      await fake.start();
      addTearDown(() => fake.http.close(force: true));
      url = fake.url;
    }
    Future<AppData> device(String email) async {
      final dir = await Directory.systemTemp.createTemp('obwod-mine');
      addTearDown(() => dir.delete(recursive: true));
      final app = AppData(openDatabase(null), dir.path);
      await app.sync.login(url!, email, 'test-haslo-12345');
      return app;
    }

    final owner = await device('owner@test.pl');
    final repo = UserRepo(owner.sync.api);
    final mail = 'swoi${DateTime.now().microsecondsSinceEpoch}@test.pl';
    await repo.save(
      User(
        email: mail,
        perms: {...starterGroups()['Pomiarowiec']!, 'client.mine'},
      ),
      password: 'test-haslo-12345',
    );
    final mineClient = Client(name: 'Przydzielony');
    final other = Client(name: 'Cudzy');
    owner.clients.save(mineClient);
    owner.clients.save(other);
    final hidden = blankProtocol(owner)..clientId = other.id;
    final shown = blankProtocol(owner)..clientId = mineClient.id;
    owner.protocols.save(hidden);
    owner.protocols.save(shown);
    await owner.sync.run();

    final worker = await device(mail);
    await worker.sync.run();
    expect(worker.clients.byId(mineClient.id), isNull);
    expect(worker.clients.byId(other.id), isNull);

    // przydział zlecenia odsłania klienta razem ze starszymi protokołami
    owner.jobs.save(
      Job(title: 'Przegląd', day: 1000, worker: mail, clientId: mineClient.id),
    );
    await owner.sync.run();
    await worker.sync.run();
    expect(worker.clients.byId(mineClient.id), isNotNull);
    expect(worker.protocols.byId(shown.id), isNotNull);
    expect(worker.clients.byId(other.id), isNull);
    expect(worker.protocols.byId(hidden.id), isNull);

    // własnego klienta widzi także po zalogowaniu gdzie indziej
    final own = Client(name: 'Sam dodał');
    worker.clients.save(own);
    expect((await worker.sync.run())!.sent, greaterThan(0));
    final second = await device(mail);
    await second.sync.run();
    expect(second.clients.all().map((c) => c.id), contains(own.id));
    await repo.delete((await repo.all()).singleWhere((u) => u.email == mail));
  });
}
