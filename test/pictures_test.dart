import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/explain.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/merge.dart';

void main() {
  test('zdjęcia zapisują się z protokołem i łączą z dwóch urządzeń', () {
    final db = openDatabase(null);
    final repo = ProtocolRepo(db);
    final p = Protocol(title: 'Test');
    repo.save(p);
    final base = readDocs(db, 'protocol')[p.id]!;
    repo.save(p..pictures.add('a'));
    final local = readDocs(db, 'protocol')[p.id]!;
    p.pictures
      ..clear()
      ..add('b');
    repo.save(p);
    final remote = readDocs(db, 'protocol')[p.id]!;

    final merged = mergeDocs('protocol', base, local, remote)!;
    writeDoc(db, 'protocol', p.id, merged);
    expect(repo.all().single.pictures, unorderedEquals(['a', 'b']));
    db.close();
  });

  test('bez zdjęć zapis i odcisk się nie zmieniają', () {
    final p = Protocol();
    final before = p.fingerprint;
    p.pictures.add('a');
    expect(p.fingerprint, isNot(before));
    p.pictures.clear();
    expect(p.fingerprint, before);
  });

  test('wyjaśnienie błędu pętli', () {
    final c = Circuit(amps: 16, zs: 3.1);
    final why = explain(Protocol(circuits: [c]), c).single;
    expect(why, contains('Zs 3,1 Ω > Za 2,875 Ω'));
    expect(why, contains('230 V / 80 A'));
    expect(explain(Protocol(), Circuit(amps: 16, zs: 0.4)), isEmpty);
  });

  test('wypełnianie w dół nie przenosi odczytów', () {
    final from = Circuit(type: 'C', amps: 20, rcdMa: 30, zs: 0.5, rcdTime: 20);
    final to = Circuit(name: 'Gniazdo 2', amps: 16, zs: 1.2);
    copySettings(from, to);
    expect((to.type, to.amps, to.rcdMa), ('C', 20, 30));
    expect((to.name, to.zs, to.rcdTime), ('Gniazdo 2', 1.2, null));
  });

  test('PDF ze zdjęciami ma więcej stron', () async {
    ByteData font(String name) =>
        ByteData.view(File('assets/fonts/$name').readAsBytesSync().buffer);
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    Future<int> size(List<(String, Uint8List)> pictures) async =>
        (await buildProtocolPdf(
          protocol: Protocol(circuits: [Circuit(amps: 16)]),
          client: null,
          setting: (_) => '',
          regular: font('DejaVuSans.ttf'),
          bold: font('DejaVuSans-Bold.ttf'),
          pictures: pictures,
        )).length;
    final without = await size(const []);
    final three = await size([for (var i = 0; i < 3; i++) ('Kuchnia', png)]);
    expect(three, greaterThan(without));
  });
}
