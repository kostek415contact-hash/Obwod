import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/boards/data/board.dart';
import 'package:obwod/modules/boards/data/device.dart';
import 'package:obwod/modules/lock/data/app_lock.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/purchases/data/receipt_parser.dart';
import 'package:obwod/modules/settings/data/settings.dart';
import 'package:obwod/modules/sync/data/documents.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('obwod'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('PIN ustawiony w ustawieniach od razu widzi blokada programu', () async {
    final gate = AppLock(dir.path);
    expect(gate.enabled, isFalse);
    await AppLock(dir.path).setPin('1234');
    expect(gate.enabled, isTrue);
    expect(await gate.check('1234'), isTrue);
    AppLock(dir.path).disable();
    expect(gate.enabled, isFalse);
  });

  test('opakowanie z nazwy na paragonie liczy się jako sztuki', () {
    final receipt = parseReceipt([
      'Kołki 100 SZI Z 29',
      '1 szt. * 20,00 = 20,00A',
    ]);
    final line = receipt.lines.single;
    expect(line.pack, 100);
    expect(line.stockQty, 100000);
    expect(line.stockPrice, 20);
    line.split = false;
    expect(line.stockQty, 1000);
    for (final name in ['Przewód 3x2,5', 'Puszka fi60', 'Wago 221-413 5 szt']) {
      expect(packIn(name), 1, reason: name);
    }
  });

  test('RCD bez obwodów dostaje wyłączniki stojące za nią', () {
    final rcd = Device(kind: 'rcd', rcdMa: 30, rcdType: 'A');
    final a = Device(), b = Device(), before = Device();
    final board = Board(
      clientId: 'k',
      name: 'RG',
      devices: [before, rcd, a, b],
    );
    expect(board.loneRcds, [rcd]);
    expect(board.behindLone.keys, [a, b]);
    a.rcdId = rcd.id;
    expect(board.behindLone, isEmpty);
  });

  test('logo zapisane w ustawieniach jest wspólne dla urządzeń', () async {
    final db = openDatabase('${dir.path}/a.db');
    addTearDown(db.close);
    final png = [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0];
    final files = ProtocolFiles(dir.path, SettingsRepo(db));
    await files.setLogo(png);
    final doc = readDocs(db, 'company')[SettingsRepo.logo]!;

    final other = openDatabase('${dir.path}/b.db');
    addTearDown(other.close);
    writeDoc(other, 'company', SettingsRepo.logo, doc);
    final there = ProtocolFiles('${dir.path}/b', SettingsRepo(other));
    expect(there.logoNow(), png);

    await files.removeLogo();
    expect(files.logoNow(), isNull);
  });

  test('zniekształcone „szt” i ręczna liczba sztuk', () {
    for (final name in ['A 1OO SZT', 'B 100 SZ T', 'C 100SZ1 2 29']) {
      expect(packIn(name), 100, reason: name);
    }
    final line = parseReceipt([
      'Opaski',
      '2 szt. * 10,00 = 20,00A',
    ]).lines.single..manualPack = 50;
    expect(line.stockQty, 100000);
    expect(line.stockPrice, 20);
  });

  test(
    'główny pomiarowiec przechodzi na drugie urządzenie, a usunięcie też',
    () {
      final a = openDatabase('${dir.path}/a.db'),
          b = openDatabase('${dir.path}/b.db');
      addTearDown(a.close);
      addTearDown(b.close);
      // świeże urządzenie niczego nie wysyła
      expect(readDocs(b, 'preset'), isNot(contains('inspector-default')));
      SettingsRepo(a)
        ..set('proto.inspector', 'Jan Testowy')
        ..set('proto.inspectorCert', 'E/1/TEST');
      writeDoc(
        b,
        'preset',
        'inspector-default',
        readDocs(a, 'preset')['inspector-default']!,
      );
      expect(SettingsRepo(b).get('proto.inspector'), 'Jan Testowy');
      expect(SettingsRepo(b).get('proto.inspectorCert'), 'E/1/TEST');
      SettingsRepo(a)
        ..set('proto.inspectorGone', '1')
        ..set('proto.inspector', '');
      writeDoc(
        b,
        'preset',
        'inspector-default',
        readDocs(a, 'preset')['inspector-default']!,
      );
      expect(SettingsRepo(b).get('proto.inspector'), '');
    },
  );
}
