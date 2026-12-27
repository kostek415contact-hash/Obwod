import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/database.dart';
import 'package:obwod/modules/clients/clients.dart';
import 'package:obwod/modules/protocols/protocol_pdf.dart';
import 'package:obwod/modules/protocols/protocols.dart';
import 'package:obwod/modules/settings/settings.dart';
import 'package:obwod/modules/sync/documents.dart';

void main() {
  Verdict check(Circuit c, {String network = 'TN-S', bool strict = false}) =>
      assess(c, network: network, u0: 230, strict: strict).verdict;

  test('ocena obwodu na granicach', () {
    Circuit b16({double? zs, double? riso = 500}) =>
        Circuit(amps: 16, zs: zs, riso: riso);
    // B16: Ia = 80 A, Zs dopuszczalna 2,875 Ω
    expect(check(b16(zs: 2.875)), Verdict.ok);
    expect(check(b16(zs: 2.88)), Verdict.fail);
    expect(check(b16(zs: 2), strict: true), Verdict.fail);
    expect(check(Circuit(type: 'C', amps: 16, zs: 1.5, riso: 9)), Verdict.fail);
    expect(check(b16(zs: 1, riso: 0.99)), Verdict.fail);
    expect(check(b16(zs: 1, riso: null)), Verdict.incomplete);
    expect(check(b16()), Verdict.incomplete);

    Circuit rcd({double? t = 25, double? i = 22, bool s = false}) => Circuit(
      amps: 16,
      zs: 1,
      riso: 9,
      rcdMa: 30,
      rcdTime: t,
      rcdTrip: i,
      selective: s,
    );
    expect(check(rcd()), Verdict.ok);
    expect(check(rcd(t: 301)), Verdict.fail);
    expect(check(rcd(i: 31)), Verdict.fail);
    expect(check(rcd(i: 14)), Verdict.fail);
    expect(check(rcd(t: 40, s: true)), Verdict.fail);
    expect(check(rcd(t: null)), Verdict.incomplete);
    // TT z RCD: liczy się 50 V / IΔn
    final tt = rcd()..zs = 800;
    expect(check(tt, network: 'TT'), Verdict.ok);
    expect(check(tt), Verdict.fail);
    expect(parseNumber('1,25'), 1.25);
    expect(parseNumber('-1'), isNull);
    expect(parseNumber('abc'), isNull);
    expect(formatNumber(100, 0), '100');
    expect(formatNumber(2.875), '2,88');
    expect(Protocol().verdict, Verdict.incomplete);
  });

  test('zapis, dokument synchronizacji i PDF', () async {
    final db = openDatabase(null);
    final repo = ProtocolRepo(db);
    final p = Protocol(
      title: 'Dom',
      circuits: [
        for (var i = 0; i < 40; i++)
          Circuit(name: 'Gniazda $i', amps: 16, zs: 0.6, riso: 500),
      ],
    );
    repo.save(p);
    expect(repo.all().single.circuits, hasLength(40));
    expect(repo.all().single.verdict, Verdict.ok);

    final other = openDatabase(null);
    final doc = readDocs(db, 'protocol')[p.id]!;
    writeDoc(other, 'protocol', p.id, doc);
    expect(readDocs(other, 'protocol')[p.id]!.same(doc), isTrue);
    expect(
      () => writeDoc(other, 'protocol', 'x', Doc({...doc.data, 'data': '[]'})),
      throwsA(anything),
    );

    ByteData font(String name) =>
        File('assets/fonts/$name').readAsBytesSync().buffer.asByteData();
    final pdf = await buildProtocolPdf(
      protocol: p,
      client: Client(name: 'Zażółć'),
      setting: SettingsRepo(db).get,
      regular: font('DejaVuSans.ttf'),
      bold: font('DejaVuSans-Bold.ttf'),
    );
    File('build/protokol-test.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(pdf);
  });

  test('przywracanie kopii', () {
    final dir = Directory.systemTemp.createTempSync('obwod');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = openDatabase('${dir.path}/obwod.db');
    final clients = ClientRepo(db);
    final settings = SettingsRepo(db);
    clients.save(Client(name: 'Z kopii'));
    backupDatabase(db, '${dir.path}/kopia.db');
    clients.save(Client(name: 'Po kopii'));
    settings
      ..set('sync.token', 'klucz')
      ..set('sync.cursor', 'x');
    restoreDatabase(db, '${dir.path}/kopia.db', dir.path);
    expect(clients.all().map((c) => c.name), ['Z kopii']);
    expect(settings.get('sync.token'), 'klucz');
    expect(settings.get('sync.cursor'), '');
    expect(File('${dir.path}/przed-przywroceniem.db').existsSync(), isTrue);

    File('${dir.path}/zly.db').writeAsStringSync('to nie baza');
    expect(
      () => restoreDatabase(db, '${dir.path}/zly.db', dir.path),
      throwsA(anything),
    );
    expect(clients.all(), hasLength(1));
    db.close();
  });
}
