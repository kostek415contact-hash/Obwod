import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/modules/protocols/data/pe6.dart';

void main() {
  test('punkty, izolacja, RCD i ciągłość z pliku PE6', () {
    final dir = Directory.systemTemp.createTempSync('pe6');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/a.pe6';
    final db = sqlite3.open(path);
    db.execute(
      'CREATE TABLE Tree(TREk_1_ID INTEGER, TRE_Parent INTEGER, TRE_Name TEXT)',
    );
    db.execute("INSERT INTO Tree VALUES(1,0,'Dom'),(2,1,'Kuchnia')");
    void table(String name, List<String> columns, List<List<Object>> rows) {
      final all = ['TAB_TreID', 'TAB_RowTyp', 'TAB_Index', ...columns];
      db.execute('CREATE TABLE $name(${all.join(',')})');
      for (final (i, r) in rows.indexed) {
        db.execute(
          'INSERT INTO $name VALUES(${all.map((_) => '?').join(',')})',
          [2, 1, i, ...r],
        );
      }
    }

    const fuse = ['TAB_Name', 'TAB_FuseName', 'TAB_FuseType', 'TAB_FuseIn'];
    table(
      'TableR01',
      [...fuse, 'TAB_FuseIa', 'TAB_Zs', 'TAB_TypSieci'],
      [
        ['Gniazdo 1', 'F1', 'B', '16', '80', '0,45', 'TN-S'],
        ['Gniazdo 2', 'F1', 'B', '16', '80', '0,51', 'TN-S'],
      ],
    );
    table(
      'TableR08',
      [...fuse, 'TAB_RL1N', 'TAB_RL1PE', 'TAB_RNPE', 'TAB_Uiso'],
      [
        ['Obwód gniazd', 'F1', 'B', '16', '>999000000', '500000000', '', '500'],
      ],
    );
    table(
      'TableR05',
      [...fuse, 'TAB_FuseIdn', 'TAB_Ia', 'TAB_trcd', 'TAB_Ud'],
      [
        ['Gniazdo 1', 'F1', 'A', '', '0,03', '22', '18', '1'],
      ],
    );
    table(
      'TableR06',
      [...fuse, 'TAB_Rs'],
      [
        ['Gniazdo 2', 'F1', '', '', '0,2'],
      ],
    );
    table('TableR09', fuse, [
      ['Kabel', '', '', ''],
    ]);
    db.close();

    final data = readPe6(path);
    // trzeci punkt to badanie RCD, osobno od pętli
    expect(data.circuits, hasLength(3));
    final [a, b, rcd] = data.circuits;
    expect(
      (a.room, a.floor, a.symbol, a.zs, a.ia),
      ('Kuchnia', 'Dom', 'F1', 0.45, 80),
    );
    expect(a.iso, {'L-N': '>999', 'L-PE': '500'});
    expect((a.isoShared, b.isoShared), (false, true));
    expect((a.rcdMa, a.rcdShared, a.rcdTime), (30, true, null));
    expect(
      (rcd.rcdMa, rcd.rcdType, rcd.rcdTrip, rcd.rcdTime),
      (30, 'A', 22, 18),
    );
    expect((rcd.zs, rcd.testsRcd, rcd.noLoop), (null, true, true));
    expect(b.pe, 0.2);
    expect(data.skipped, {'TableR09': 1});
    expect(readPe6(path).circuits.map((c) => c.id), [a.id, b.id, rcd.id]);
  });

  test('nazwa zabezpieczenia inna niż F1 to jego model', () {
    final dir = Directory.systemTemp.createTempSync('pe6');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/m.pe6';
    final db = sqlite3.open(path);
    db.execute(
      'CREATE TABLE Tree(TREk_1_ID INTEGER, TRE_Parent INTEGER, TRE_Name TEXT)',
    );
    db.execute(
      'CREATE TABLE TableR01(TAB_TreID, TAB_RowTyp, TAB_Index, TAB_Name, '
      'TAB_FuseName, TAB_FuseType, TAB_FuseIn, TAB_Zs, TAB_TypSieci)',
    );
    db.execute(
      "INSERT INTO TableR01 VALUES(0,1,0,'Gniazdo','G61','B','16','0,4','')",
    );
    db.close();
    final c = readPe6(path).circuits.single;
    expect((c.breaker, c.symbol, c.type, c.amps), ('G61', '', 'B', 16));
  });

  test('inny plik jest odrzucany', () {
    final dir = Directory.systemTemp.createTempSync('pe6');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/x.pe6').writeAsStringSync('nie baza');
    expect(() => readPe6('${dir.path}/x.pe6'), throwsFormatException);
  });
}
