import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:path/path.dart' as p;

/// Pełna próba na prawdziwym PocketBase (ścieżka w OBWOD_TEST_PB) i skryptem
/// z serwera: kopia bazy testowej, zmiany, przywrócenie, synchronizacja.
void main() {
  final binary = Platform.environment['OBWOD_TEST_PB'];

  test(
    'kopia bazy testowej wraca razem z danymi w aplikacji',
    () async {
      final root = Directory.systemTemp.createTempSync('obwod');
      final dir = p.join(root.path, 'pb');
      final testData = p.join(dir, 'pb_data_test');
      final copies = p.join(root.path, 'kopie');
      for (final d in ['pb_migrations', 'pb_data', 'pb_data_test']) {
        Directory(p.join(dir, d)).createSync(recursive: true);
      }
      for (final f in Directory(
        'server/pb_migrations',
      ).listSync().cast<File>()) {
        f.copySync(p.join(dir, 'pb_migrations', p.basename(f.path)));
      }
      File(binary!).copySync(p.join(dir, 'pocketbase'));
      await Process.run('chmod', ['755', p.join(dir, 'pocketbase')]);
      final env = {
        'PB_DIR': dir,
        'KOPIE_DIR': copies,
        'KOPIE_CONF': p.join(root.path, 'conf'),
        'BIN_DIR': p.join(root.path, 'bin'),
        'UNIT_DIR': p.join(root.path, 'units'),
        'SKIP_SERVICE': '1',
        'TAK': '1',
      };
      Future<String> sh(List<String> args) async {
        final r = await Process.run('sh', args, environment: env);
        expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
        return '${r.stdout}';
      }

      Future<Process> serve(String data) async {
        final process = await Process.start(p.join(dir, 'pocketbase'), [
          'serve',
          '--http=127.0.0.1:8096',
          '--dir=$data',
          '--migrationsDir=${p.join(dir, 'pb_migrations')}',
        ]);
        process.stdout.drain<void>();
        process.stderr.drain<void>();
        for (var i = 0; i < 100; i++) {
          final ok = await Process.run('curl', [
            '-fsS',
            'http://127.0.0.1:8096/api/health',
          ]);
          if (ok.exitCode == 0) return process;
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        process.kill();
        fail('serwer nie wstał');
      }

      Future<void> stop(Process process) async {
        process.kill();
        await process.exitCode;
      }

      // baza główna istnieje i ma zostać nietknięta
      await stop(await serve(p.join(dir, 'pb_data')));

      var server = await serve(testData);
      AppData device(String name) {
        final home = Directory(p.join(root.path, name))..createSync();
        return AppData(openDatabase(null), home.path);
      }

      final app = device('a');
      await app.sync.createOwner(
        '127.0.0.1:8096',
        'a@test.pl',
        'test-haslo-12345',
      );
      final kept = Client(name: 'Próba');
      app.clients.save(kept);
      // prawdziwy obraz: serwer odrzuca pliki, które nim nie są
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhWpH2wAAAABJRU5ErkJggg==',
      );
      final picture = await app.photos.addBytes(kept.id, 'salon', png, 'png');
      final up = (await app.sync.run())!;
      expect([up.files, up.failedFiles], [1, 0]);

      await sh(['tools/serwer-kopie.sh']);
      final bin = p.join(root.path, 'bin', 'obwod-kopia');
      await sh([bin, 'teraz']);
      final file = Directory(p.join(copies, 'testowa', 'dzienne'))
          .listSync()
          .single
          .path;

      // po kopii: usunięcie, nowy klient i utrata pliku na serwerze
      app.clients.delete(kept.id);
      app.clients.save(Client(name: 'Po kopii'));
      await app.syncNow();
      expect(app.syncProblem, isFalse, reason: app.syncStatus.value);

      await stop(server);
      await sh([bin, 'przywroc', file]);
      server = await serve(testData);

      // urządzenie, które było zsynchronizowane
      await app.syncNow();
      expect(app.syncProblem, isFalse, reason: app.syncStatus.value);
      final names = [for (final c in app.clients.all()) c.name]..sort();
      expect(names, ['Po kopii', 'Próba']);
      expect(
        app.sync.conflicts().map((c) => c.reason),
        contains('serwer przywrócono z kopii'),
      );

      // czyste urządzenie widzi przywrócone dane razem ze zdjęciem
      final fresh = device('b');
      await fresh.sync.login('127.0.0.1:8096', 'a@test.pl', 'test-haslo-12345');
      await fresh.syncNow();
      expect([for (final c in fresh.clients.all()) c.name]..sort(), [
        'Po kopii',
        'Próba',
      ]);
      final restored = fresh.photos.all().single;
      expect(restored.id, picture.id);
      expect(fresh.photos.file(restored).readAsBytesSync(), png);
      await stop(server);

      // baza główna bez kont i danych, tak jak przed próbą
      server = await serve(p.join(dir, 'pb_data'));
      final empty = device('c');
      await expectLater(
        empty.sync.login('127.0.0.1:8096', 'a@test.pl', 'test-haslo-12345'),
        throwsA(anything),
      );
      await stop(server);
      root.deleteSync(recursive: true);
    },
    skip: binary == null ? 'brak OBWOD_TEST_PB' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
