import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/sync/data/pairing.dart';
import 'package:path/path.dart' as p;

void main() {
  test('kod QR: adres i e-mail, bez hasła', () {
    final code = pairingCode('http://192.168.1.10:8090', 'jan+a@test.pl');
    expect(readPairing(code), (
      server: 'http://192.168.1.10:8090',
      email: 'jan+a@test.pl',
    ));
    expect(readPairing('https://example.com'), isNull);
    expect(readPairing('5901234123457'), isNull);
    // obcy serwer bez szyfrowania
    expect(readPairing(pairingCode('http://8.8.8.8', '')), isNull);
  });

  test('adresy komputera: bez Dockera, najpierw sieć domowa', () {
    expect(
      sortAddresses([
        ('lo', '127.0.0.1'),
        ('docker0', '172.17.0.1'),
        ('wg0', '10.0.0.2'),
        ('enp5s0', '192.168.1.20'),
        ('vEthernet (WSL)', '172.20.0.1'),
        ('eth1', '169.254.3.4'),
      ]),
      ['192.168.1.20', '10.0.0.2'],
    );
  });

  test('pobranie serwera sprawdza sumę kontrolną', () async {
    final name = Platform.isWindows ? 'pocketbase.exe' : 'pocketbase';
    final system = Platform.isWindows ? 'windows' : 'linux';
    final zipName = 'pocketbase_${pocketbaseVersion}_${system}_amd64.zip';
    final zip = ZipEncoder().encode(
      Archive()..addFile(ArchiveFile.string(name, 'program')),
    );
    var sum = sha256.convert(zip).toString();
    final http = await HttpServer.bind('127.0.0.1', 0);
    http.listen((r) async {
      if (r.uri.path.endsWith('checksums.txt')) {
        r.response.write('$sum  $zipName\n');
      } else {
        r.response.add(zip);
      }
      await r.response.close();
    });
    final dir = Directory.systemTemp.createTempSync('obwod');
    final server = LocalServer(
      p.join(dir.path, 'serwer'),
      download: 'http://127.0.0.1:${http.port}',
    );

    sum = '0' * 64;
    await expectLater(server.install(), throwsFormatException);
    expect(server.installed, isFalse);
    expect(File(server.executable).existsSync(), isFalse);

    sum = sha256.convert(zip).toString();
    await server.install();
    expect(server.installed, isTrue);
    expect(File(server.executable).readAsStringSync(), 'program');

    expect(server.autostart, isFalse);
    server.autostart = true;
    expect(server.autostart, isTrue);

    await http.close(force: true);
    dir.deleteSync(recursive: true);
  });

  // na GitHubie: prawdziwy PocketBase, ścieżka w OBWOD_TEST_PB
  final binary = Platform.environment['OBWOD_TEST_PB'];
  test('serwer z programu przyjmuje pierwsze konto', () async {
    final dir = Directory.systemTemp.createTempSync('obwod');
    final server = LocalServer(
      p.join(dir.path, 'serwer'),
      port: 8095,
      migrations: () async => {
        for (final f in Directory(
          'server/pb_migrations',
        ).listSync().cast<File>())
          p.basename(f.path): await f.readAsString(),
      },
    );
    Directory(server.directory).createSync();
    File(binary!).copySync(server.executable);
    await Process.run('chmod', ['755', server.executable]);
    File(p.join(server.directory, 'wersja'))
        .writeAsStringSync(pocketbaseVersion);

    await server.start();
    expect(await server.running(), isTrue);
    final app = AppData(openDatabase(null), dir.path);
    await app.sync.createOwner(
      '127.0.0.1:8095',
      'a@test.pl',
      'test-haslo-12345',
    );
    expect(app.sync.loggedIn, isTrue);
    expect(app.sync.role, 'owner');

    // program po awarii odnajduje swój serwer i umie go zatrzymać
    final again = LocalServer(server.directory, port: 8095);
    expect(await again.running(), isTrue);
    await server.stop();
    expect(await server.healthy(), isFalse);

    // drugi start na tych samych danych
    await server.start();
    await app.sync.login('127.0.0.1:8095', 'a@test.pl', 'test-haslo-12345');
    await server.stop();
    dir.deleteSync(recursive: true);
  }, skip: binary == null ? 'brak OBWOD_TEST_PB' : false);
}
