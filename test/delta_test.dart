import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/updates/data/delta.dart';
import 'package:obwod/modules/updates/data/updater.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('delta'));
  tearDown(() => temp.deleteSync(recursive: true));

  Directory tree(String name, Map<String, String> files) {
    final dir = Directory('${temp.path}/$name')..createSync();
    for (final e in files.entries) {
      File('${dir.path}/${e.key}')
        ..createSync(recursive: true)
        ..writeAsStringSync(e.value);
    }
    return dir;
  }

  test('pobiera tylko zmienione i nowe pliki, przez HTTP Range', () async {
    final old = tree('old', {
      'obwod': 'program',
      'lib/engine.so': 'silnik',
      'lib/app.so': 'stara',
      'zbedny': 'x',
    });
    final next = tree('new', {
      'obwod': 'program',
      'lib/engine.so': 'silnik',
      'lib/app.so': 'nowa wersja',
      'data/nowy': 'n',
    });
    // prawa pliku są tylko na Linuksie, gdzie ta aktualizacja działa
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', '${next.path}/obwod']);
    }
    final (manifest, pack) = buildPack(next);
    final entries = parseManifest(manifest);
    expect(
      [for (final e in changed(entries, old)) e.path],
      ['data/nowy', 'lib/app.so'],
    );

    final server = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(server.close);
    server.listen((request) {
      final m = RegExp(r'bytes=(\d+)-(\d+)')
          .firstMatch(request.headers.value('range')!)!;
      request.response
        ..statusCode = 206
        ..add(pack.sublist(int.parse(m[1]!), int.parse(m[2]!) + 1))
        ..close();
    });
    final uri = Uri.parse('http://127.0.0.1:${server.port}/pack');
    final out = Directory('${temp.path}/out');
    await assemble(
      entries,
      old,
      out,
      (e) => fetchRange(uri, e.offset, e.length),
    );
    expect(File('${out.path}/lib/app.so').readAsStringSync(), 'nowa wersja');
    expect(File('${out.path}/lib/engine.so').readAsStringSync(), 'silnik');
    expect(File('${out.path}/zbedny').existsSync(), isFalse);
    if (!Platform.isWindows) {
      expect(File('${out.path}/obwod').statSync().mode & 0x49, isNot(0));
    }
  });

  test('uszkodzony plik i ścieżka poza katalogiem są odrzucane', () async {
    final next = tree('new', {'a': '1'});
    final entries = parseManifest(buildPack(next).$1);
    expect(
      assemble(
        entries,
        Directory('${temp.path}/brak'),
        Directory('${temp.path}/out'),
        (e) async => gzip.encode([1, 2]),
      ),
      throwsA(isA<FileSystemException>()),
    );
    final sum = entries.single.sum;
    for (final path in ['../x', '/etc/x', 'a/../../x']) {
      expect(
        () => parseManifest('obwod-manifest 1\n$sum 0 1 - $path'),
        throwsFormatException,
      );
    }
  });

  test(
    'aktualizacja różnicowa tylko gdy wydanie ją ma i tylko na Linuksie',
    () {
      const full = 'aa  obwod-9.0.0-linux.tar.gz\nbb  obwod-9.0.0.apk';
      const sums =
          '$full\ncc  obwod-9.0.0-linux.manifest\ndd  obwod-9.0.0-linux.pack';
      expect(pickUpdate(sums, 'linux', '1.0.0')!.delta!.sum, 'cc');
      expect(pickUpdate(full, 'linux', '1.0.0')!.delta, isNull);
      expect(pickUpdate(sums, 'android', '1.0.0')!.delta, isNull);
    },
  );

  test('wkładki gG i własne zabezpieczenia', () {
    final c = Circuit(type: 'gG', amps: 16);
    expect(c.tripCurrent, 120);
    c.type = 'gG 5s';
    expect(c.tripCurrent, 70);
    c.amps = 35;
    expect(c.tripCurrent, isNull);
    final tt = Circuit(type: 'gG', amps: 16, zs: 0.5);
    expect(assess(tt, network: 'TN-S', u0: 230).loop, Verdict.ok);
    expect(assess(tt, network: 'TT', u0: 230).loop, Verdict.incomplete);
    final p = Protocol()..circuits.add(Circuit(type: 'gG 80 A', ia: 800));
    p.circuits.add(Circuit(type: 'inne', ia: 5));
    expect(ownProtections([p]), {'gG 80 A': 800});
    expect(p.circuits.first.tripCurrent, 800);
  });

  test('producent i model: zapis, powielanie i opis', () {
    final c = Circuit(
      maker: 'Eaton',
      breaker: 'CLS6',
      rcdMaker: 'Hager',
      rcdModel: 'CDC',
    );
    final copy = Circuit.fromJson(c.blankCopy().toJson());
    expect(copy.breakerProduct, 'Eaton CLS6');
    expect(copy.rcdProduct, 'Hager CDC');
  });
}
