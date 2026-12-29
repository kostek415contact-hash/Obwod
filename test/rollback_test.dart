import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';

import 'support/fake_server.dart';

/// Serwer cofnięty migawką: nie zmienia się nic poza tym, że ma mniej zmian.
void main() {
  test('po cofnięciu serwera każde urządzenie dosyła swoje', () async {
    final fake = FakeServer();
    await fake.start();
    addTearDown(() => fake.http.close(force: true));
    Future<AppData> device(String who) async {
      final dir = Directory.systemTemp.createTempSync('obwod');
      addTearDown(() => dir.deleteSync(recursive: true));
      final app = AppData(openDatabase(null), dir.path);
      await app.sync.login(fake.url, '$who@test.pl', 'test-haslo-12345');
      await app.sync.run();
      return app;
    }

    final a = await device('owner'), b = await device('worker');
    a.clients.save(Client(name: 'Przed migawką'));
    await a.sync.run();
    await b.sync.run();
    final snapshot = List.of(fake.changes);
    b.clients.save(Client(name: 'Od pracownika'));
    await b.sync.run();
    a.clients.save(Client(name: 'Od właściciela'));
    await a.sync.run();
    await b.sync.run();

    fake.changes
      ..clear()
      ..addAll(snapshot);
    await a.sync.run();
    await b.sync.run();
    await a.sync.run();

    for (final app in [a, b]) {
      expect(
        app.clients.all().map((c) => c.name),
        unorderedEquals(['Przed migawką', 'Od pracownika', 'Od właściciela']),
      );
      expect(app.sync.conflicts(), isEmpty);
      expect(app.sync.hasPending(), isFalse);
    }
    expect(fake.changes.map((c) => c['rid']).toSet(), hasLength(3));
  });
}
