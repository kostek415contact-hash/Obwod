import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/server/data/server_status.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/change_api.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/change_log.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/users/data/access.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:path/path.dart' as p;

const _password = 'test-haslo-12345';
const _address = '127.0.0.1:8097';
const _path = '/api/collections/changes/records';

/// Kolekcja „changes” na prawdziwym PocketBase (ścieżka w OBWOD_TEST_PB):
/// paczki, powtórzenia, kolejność, uprawnienia i tylko dopisywanie.
void main() {
  final binary = Platform.environment['OBWOD_TEST_PB'];

  test(
    'zmiany na serwerze: paczki, uprawnienia, tylko dopisywanie',
    () async {
      final root = Directory.systemTemp.createTempSync('obwod');
      final process = await Process.start(binary!, [
        'serve',
        '--http=$_address',
        '--dir=${p.join(root.path, 'pb_data')}',
        '--migrationsDir=${p.absolute('server/pb_migrations')}',
      ]);
      addTearDown(() async {
        process.kill();
        await process.exitCode;
        root.deleteSync(recursive: true);
      });
      process.stdout.drain<void>();
      process.stderr.drain<void>();
      var up = false;
      for (var i = 0; i < 100 && !up; i++) {
        final r = await Process.run('curl', [
          '-fsS',
          'http://$_address/api/health',
        ]);
        up = r.exitCode == 0;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(up, isTrue, reason: 'serwer nie wstał');

      AppData app() =>
          AppData(openDatabase(null), root.createTempSync('app').path);
      final owner = app();
      await owner.sync.createOwner(_address, 'a@test.pl', _password);
      final repo = UserRepo(owner.sync.api);
      Future<ChangeApi> account(String email, Set<String> perms) async {
        await repo.save(
          User(email: email, perms: perms),
          password: _password,
        );
        final a = app();
        await a.sync.login(_address, email, _password);
        return ChangeApi(a.sync.api);
      }

      final boss = ChangeApi(owner.sync.api);
      final fitter = await account(
        'm@test.pl',
        withLevel(withLevel({}, 'quote', Level.edit), 'client', Level.edit),
      );
      ChangeLog log(String email) => ChangeLog(HlcClock(email), author: email);
      final a = log('a@test.pl'), m = log('m@test.pl');

      // 120 klientów to kilka paczek
      final many = [
        for (var i = 0; i < 40; i++)
          ...a.record(
            'client',
            'klient$i',
            Doc({'name': 'K$i', 'phone': '1', 'address': ''}),
          ),
      ];
      expect(many.length, greaterThan(100));
      expect(await boss.push(many), isEmpty);
      // ta sama wysyłka drugi raz niczego nie dokłada
      expect(await boss.push(many), isEmpty);
      final all = await boss.pull();
      expect(all.changes.map((c) => c.cid).toSet(), {
        for (final c in many) c.cid,
      });
      expect(all.changes, hasLength(many.length));
      expect((await boss.pull(all.cursor)).changes, isEmpty);
      // z pobranych zmian wychodzą te same rekordy
      final copy = log('kopia')..add(all.changes);
      expect(copy.doc('client', 'klient7')!.data['name'], 'K7');

      // pracownik: klienta poprawi, pozycji cennika nie założy
      m.add((await fitter.pull()).changes);
      final good = m.record(
        'client',
        'klient1',
        Doc({'name': 'Nowa nazwa', 'phone': '1', 'address': ''}),
      );
      final bad = m.record('item', 'poz1', Doc({'name': 'x', 'price': 1}));
      final refused = await fitter.push([...good, ...bad]);
      expect(refused.map((c) => c.cid).toSet(), {for (final c in bad) c.cid});
      final news = (await boss.pull(all.cursor)).changes;
      expect(news.map((c) => c.cid).toSet(), {for (final c in good) c.cid});

      // autora sprawdza serwer
      final fake = log('a@test.pl').record(
        'client',
        'klient2',
        Doc({'name': 'podszyty', 'phone': '', 'address': ''}),
      );
      expect(await fitter.push(fake), hasLength(fake.length));

      // tylko szkic wyceny bez rabatu, pola w dowolnej kolejności na wejściu
      final draft = m.record('quote', 'w1', Doc({'title': 'S', 'draft': 1}));
      expect(await fitter.push(draft.reversed.toList()), isEmpty);
      final official = m.record('quote', 'w2', Doc({'title': 'gotowa'}));
      expect(await fitter.push(official), hasLength(official.length));

      // zmian nie da się poprawić ani skasować, nawet właścicielowi
      final first =
          ((await owner.sync.api.call('GET', _path))['items'] as List).first
              as Map<String, dynamic>;
      for (final method in ['PATCH', 'DELETE']) {
        await expectLater(
          owner.sync.api.call(
            method,
            '$_path/${first['id']}',
            body: method == 'PATCH' ? {'value': '"x"'} : null,
          ),
          throwsA(isA<ApiException>()),
        );
      }

      // stan serwera widzi i o kopię prosi tylko właściciel
      final status = (await serverStatus(owner.sync.api))!;
      expect(status.requested, isFalse);
      await askForBackup(owner.sync.api);
      expect((await serverStatus(owner.sync.api))!.requested, isTrue);
      const row = '/api/collections/server_status/records/obwodserwer0001';
      await expectLater(
        owner.sync.api.call('PATCH', row, body: {'backup': 'nigdy'}),
        throwsA(isA<ApiException>()),
      );
      expect(await serverStatus(fitter.api), isNull);
      await expectLater(askForBackup(fitter.api), throwsA(isA<ApiException>()));
      await askServer(owner.sync.api, 'pocketbase', '0.43.3');
      await saveBackupSettings(
        owner.sync.api,
        hour: 4,
        daily: 7,
        weekly: 4,
        monthly: 3,
        night: true,
      );
      final after = (await serverStatus(owner.sync.api))!;
      expect((after.action, after.hour, after.night), ('pocketbase', 4, true));
      await setServerSwitch(owner.sync.api, 'auto_files', false);
      await askServer(owner.sync.api, 'wyczysc', 'wszystko');
      await askServer(owner.sync.api, 'aktualizuj');
      final extra = (await serverStatus(owner.sync.api))!;
      expect((extra.autoFiles, extra.action), (false, 'aktualizuj'));
      // spoza listy albo ze spacją serwer nie przyjmie
      await expectLater(
        askServer(owner.sync.api, 'skasuj'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        askServer(owner.sync.api, 'przywroc', 'a b;c'),
        throwsA(isA<ApiException>()),
      );

      // bez logowania nic nie widać i nic nie wejdzie
      final guest = Api('http://$_address');
      expect((await guest.call('GET', _path))['items'], isEmpty);
      final Change one = a.record('item', 'i9', Doc({'name': 'n'})).first;
      await expectLater(
        guest.call('POST', _path, body: one.toJson()),
        throwsA(isA<ApiException>()),
      );
    },
    skip: binary == null ? 'brak OBWOD_TEST_PB' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
