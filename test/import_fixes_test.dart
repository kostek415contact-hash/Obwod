import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/modules/protocols/data/pe6.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sonel.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/protocol_imports.dart';

String _file(List<String> sql) {
  final dir = Directory.systemTemp.createTempSync('obwod');
  addTearDown(() => dir.deleteSync(recursive: true));
  final path = '${dir.path}/a.db';
  final db = sqlite3.open(path);
  sql.forEach(db.execute);
  db.close();
  return path;
}

void main() {
  test('PE6: oględziny i obwód z samą izolacją', () {
    final data = readPe6(
      _file([
        'CREATE TABLE Tree(TREk_1_ID INTEGER, TRE_Parent INTEGER, TRE_Name TEXT)',
        "INSERT INTO Tree VALUES(1,0,'Dom')",
        'CREATE TABLE TableR07(TAB_TreID, TAB_RowTyp, TAB_Index, TAB_Name, '
            'TAB_FuseName, TAB_FuseType, TAB_FuseIn, TAB_RL1PEN, TAB_Uiso)',
        "INSERT INTO TableR07 VALUES(1,1,0,'Obwód 1-f','F2','B','16',"
            "'>2000000000','500')",
        'CREATE TABLE SettingShortTable(SET_Key, SET_Value1, SET_Value2, '
            'SET_Value3)',
        "INSERT INTO SettingShortTable VALUES"
            "('ZALACZNIK.Zalacznik7.1.Table_A',"
            "'Oznaczenie obwodów, urządzeń','1','Brak'),"
            "('ZALACZNIK.Zalacznik7.3.Table_A',"
            "'Poprawność połączeń i zakończeń przewodów','2','Luźny zacisk'),"
            "('ZALACZNIK.Zalacznik7.1.Table_A','Coś nieznanego','1','Brak')",
      ]),
    );
    final c = data.circuits.single;
    expect(c.noLoop, isTrue);
    final a = assess(c, network: 'TN-C', u0: 230);
    expect(a.verdict, Verdict.ok);
    expect(Circuit.fromJson(c.toJson()).noLoop, isTrue);
    expect(data.forms, {
      'visual': '1',
      'visual.opisy': 'C',
      'visual.polaczenia.n': 'Luźny zacisk',
    });
    expect(data.unrated, 1);
  });

  test('uziemienia z miernika trafiają do tabeli i nie powtarzają się', () {
    final data = readSonel(
      _file([
        'CREATE TABLE METERS(MIE_TextName TEXT)',
        'CREATE TABLE RE(MIE_Lp, MIE_Bank, MIE_Cell, MIE_RE_RE, MIE_RE_TIME)',
        "INSERT INTO RE VALUES(1,1,4,'8.64 Ω','03.03.2025 10:46:00')",
      ]),
    );
    final p = Protocol();
    expect(addEarth(p, data), 1);
    expect(addEarth(p, data), 0);
    final row = EarthRow(p, rowIds(p, 'earth').single);
    expect(row.name, 'Pomiar 1/4');
    expect(row.get('r'), '8,64');
    expect(p.forms['earth'], '1');
  });

  testWidgets('podwójne kliknięcie otwiera punkt, pojedyncze nie', (t) async {
    t.view.physicalSize = const Size(1600, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [Circuit(name: 'Gniazdo', zs: 0.8, amps: null, rcdType: '')],
    );
    final opened = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CircuitTable(
            p,
            groupCircuits(p.circuits),
            Test.loop,
            sheet: true,
            numbers: {p.circuits.single.id: 1},
            selected: null,
            onSelect: (_) {},
            change: (f) => f(),
            onEdit: (c) => opened.add(c.name),
            onDuplicate: (_) {},
            onRemove: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('brak: In zabezpieczenia, izolacji'), findsOneWidget);
    await t.tap(find.text('1'));
    await t.pump(const Duration(seconds: 1));
    expect(opened, isEmpty);
    // także nad polem z nazwą
    await t.tap(find.text('Gniazdo'));
    await t.pump(const Duration(milliseconds: 60));
    await t.tap(find.text('Gniazdo'));
    await t.pumpAndSettle();
    expect(opened, ['Gniazdo']);
    expect(t.takeException(), isNull);
  });
}
