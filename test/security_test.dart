import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/data/secrets.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/lock/data/app_lock.dart';
import 'package:obwod/modules/lock/ui/lock_gate.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/users/data/devices.dart';

import 'support/fake_server.dart';

class MemoryStore implements SecretStore {
  final values = <String, String>{};
  bool broken = false;
  @override
  Future<Map<String, String>> readAll() async => {...values};
  @override
  Future<void> write(String key, String value) async {
    if (broken) throw const FileSystemException('brak portfela');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class NoFinger extends Fingerprint {
  const NoFinger();
  @override
  Future<bool> get available async => false;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('obwod'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('żeton trafia do magazynu kluczy, nie do bazy', () async {
    final store = MemoryStore();
    final db = openDatabase(null);
    // logowanie ze starszej wersji
    AppData(db, dir.path).settings.set('sync.token', 'stary');
    final app = AppData(db, dir.path, secrets: await Secrets.load(store));
    await app.sync.secrets.done;
    await Future<void>.delayed(Duration.zero);
    expect(app.sync.token, 'stary');
    expect(app.settings.get('sync.token'), '');
    expect(store.values.values, ['stary']);

    app.sync.token = 'nowy';
    await app.sync.secrets.done;
    expect(store.values.values, ['nowy']);
    expect(app.settings.get('sync.token'), '');
    app.sync.logout();
    await app.sync.secrets.done;
    expect(app.sync.loggedIn, isFalse);
    expect(store.values, isEmpty);

    // magazyn przestał przyjmować zapisy: logowanie nie ginie
    store.broken = true;
    app.sync.token = 'awaryjny';
    await app.sync.secrets.done;
    await Future<void>.delayed(Duration.zero);
    expect(app.settings.get('sync.token'), 'awaryjny');
    expect(app.sync.token, 'awaryjny');
  });

  test('bez magazynu kluczy zostaje po staremu', () async {
    final secrets = await Secrets.load(MemoryStore()..broken = true);
    expect(secrets.available, isFalse);
    final app = AppData(openDatabase(null), dir.path, secrets: secrets);
    app.sync.token = 'klucz';
    expect(app.settings.get('sync.token'), 'klucz');
  });

  test('PIN: zapisany jako skrót, po 5 pomyłkach trzeba czekać', () async {
    var now = DateTime(2027);
    final lock = AppLock(dir.path, clock: () => now);
    expect(lock.enabled, isFalse);
    await lock.setPin('482913');
    expect(
      File('${dir.path}/blokada.json').readAsStringSync(),
      isNot(contains('482913')),
    );
    for (var i = 0; i < 5; i++) {
      expect(await lock.check('000000'), isFalse);
    }
    expect(lock.wait, const Duration(seconds: 30));
    expect(await lock.check('482913'), isFalse);
    // licznik przetrwa ponowne uruchomienie
    final again = AppLock(dir.path, clock: () => now);
    expect(again.wait, greaterThan(Duration.zero));
    now = now.add(const Duration(seconds: 31));
    expect(await again.check('482913'), isTrue);
    again.disable();
    expect(AppLock(dir.path).enabled, isFalse);
  });

  testWidgets('blokada zasłania program do czasu PIN-u i po przerwie', (
    t,
  ) async {
    var now = DateTime(2027);
    final lock = AppLock(dir.path);
    await t.runAsync(() => lock.setPin('1234'));
    final app = AppData(openDatabase(null), dir.path);
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => LockGate(
          app,
          lock,
          child!,
          fingerprint: const NoFinger(),
          clock: () => now,
        ),
        home: const Scaffold(body: Text('dane klientów')),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('dane klientów'), findsNothing);

    Future<void> enter(String pin) async {
      for (final d in pin.split('')) {
        await t.tap(find.text(d));
      }
      await t.pump();
      await t.tap(find.byIcon(Icons.check));
      for (var i = 0; i < 100; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
    }

    await enter('1111');
    expect(find.text('Zły PIN.'), findsOneWidget);
    await enter('1234');
    expect(find.text('dane klientów'), findsOneWidget);

    Future<void> away(Duration time) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      now = now.add(time);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
    }

    await away(const Duration(seconds: 20));
    expect(find.text('dane klientów'), findsOneWidget);
    await away(const Duration(minutes: 2));
    expect(find.text('dane klientów'), findsNothing);
    expect(find.text('Podaj PIN'), findsOneWidget);

    // komputer: okno zostaje w tle bez fokusu i blokuje się bez powrotu
    await enter('1234');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump(const Duration(seconds: 61));
    expect(find.text('Podaj PIN'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Podaj PIN'), findsOneWidget);
  });

  test('Tailscale po http, obce adresy nadal tylko po https', () {
    expect(normalizeServer('100.101.2.3:8090'), 'http://100.101.2.3:8090');
    expect(normalizeServer('dom.tail1.ts.net:8090'), contains('http://'));
    expect(() => normalizeServer('100.200.2.3:8090'), throwsFormatException);
    expect(() => normalizeServer('8.8.8.8'), throwsFormatException);
  });

  test('urządzenie trafia na listę, a hasło zmienia się z programu', () async {
    HttpOverrides.global = null;
    final server = FakeServer();
    await server.start();
    final app = AppData(openDatabase(null), dir.path);
    await app.sync.login(server.url, 'worker@test.pl', 'test-haslo-12345');
    await app.sync.run();
    await app.sync.run();
    final list = await DeviceRepo(app.sync.api).all();
    expect(list.single.device, app.sync.device);
    await app.sync.changePassword('test-haslo-12345', 'zupelnie-nowe-haslo');
    expect(server.users['worker']!['password'], 'zupelnie-nowe-haslo');
    expect(app.sync.loggedIn, isTrue);
    await server.http.close(force: true);
  });

  test(
    'po przywróceniu serwera urządzenie dosyła to, czego brak w kopii',
    () async {
      HttpOverrides.global = null;
      final server = FakeServer();
      await server.start();
      server.users['owner']!['epoch'] = '';
      final app = AppData(openDatabase(null), dir.path);
      await app.sync.login(server.url, 'owner@test.pl', 'test-haslo-12345');
      final kept = Client(name: 'Próba');
      app.clients.save(kept);
      await app.sync.run();
      final copy = [
        for (final r in server.changes) {...r},
      ];

      // po kopii: usunięcie i nowy klient
      app.clients.delete(kept.id);
      app.clients.save(Client(name: 'Po kopii'));
      await app.sync.run();

      server.changes
        ..clear()
        ..addAll(copy);
      server.users['owner']!['epoch'] = '1';
      await app.sync.run();

      final names = [for (final c in app.clients.all()) c.name]..sort();
      // usunięcie to też zmiana: nie wraca
      expect(names, ['Po kopii']);
      expect(app.sync.conflicts(), isEmpty);
      expect({
        for (final c in server.changes)
          if (c['kind'] == 'client') c['rid'],
      }, hasLength(2));
      await server.http.close(force: true);
    },
  );
}
