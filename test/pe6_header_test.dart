import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/pe6.dart';
import 'package:obwod/modules/protocols/data/pe6_apply.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sets.dart';

/// Wymyślony plik o układzie PE6.
String file(Directory dir) {
  final path = '${dir.path}/a.pe6';
  final db = sqlite3.open(path);
  db.execute(
    'CREATE TABLE Tree(TREk_1_ID INTEGER, TRE_Parent INTEGER, TRE_Name TEXT)',
  );
  db.execute('CREATE TABLE TableR01(TAB_TreID, TAB_RowTyp, TAB_Index)');
  db.execute('CREATE TABLE SettingShortString(SET_Key, SET_Value)');
  const place = 'Polna 1 00-001 Przykładowo';
  for (final e in {
    'NumerProtokoluValue': 'AB/7',
    'PrzyczynaPomiarow': 'Badania okresowe',
    'Pogoda': 'Sucho',
    'Obiekt': place,
    'Wlasciciel': 'Jan Testowy $place',
    'DataPomiarow': '03.02.2025',
    'DataKolejnychPomiarow': '03.02.2030',
  }.entries) {
    db.execute('INSERT INTO SettingShortString VALUES(?,?)', [
      'ProtocolClassMainSettings.${e.key}',
      e.value,
    ]);
  }
  db.execute(
    'CREATE TABLE SettingShortTable'
    '(SET_Key, SET_Value1, SET_Value2, SET_Value3, SET_Value4, SET_Value5)',
  );
  for (final row in [
    ['INSTALATORZY', 'Adam', 'Pierwszy', '', 'E/1', 'Pomiarowiec'],
    ['INSTALATORZY', 'Ewa', 'Druga', '', 'D/2', 'Sprawdzający'],
    ['MIERNIKI', 'SONEL S.A.', 'MPI-520', 'XX0001', '', ''],
  ]) {
    db.execute('INSERT INTO SettingShortTable VALUES(?,?,?,?,?,?)', row);
  }
  db.execute(
    'CREATE TABLE ZASOBY(ZAS_Key, ZAS_Name, ZAS_Description, ZAS_Value BLOB)',
  );
  Uint8List pdf(String mark) => Uint8List.fromList(utf8.encode('%PDF-$mark'));
  db.execute('INSERT INTO ZASOBY VALUES(?,?,?,?),(?,?,?,?),(?,?,?,?)', [
    'uprawnieniaPomiarowca', '', 'nr D/2', pdf('druga'), //
    'uprawnieniaPomiarowca', '', 'nr E/1', pdf('pierwszy'),
    'swiadectwoWzorcowania', '', 'MPI-520 (nr XX0001)', pdf('miernik'),
  ]);
  db.execute('CREATE TABLE AktyPrawne(AKT_Text, AKT_Using)');
  db.execute("INSERT INTO AktyPrawne VALUES('Ustawa A',1),('Ustawa B',0)");
  db.close();
  return path;
}

void main() {
  late Directory dir;
  late AppData app;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('pe6h');
    app = AppData(openDatabase(null), dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('dane protokołu, klient, osoby, miernik i skany', () async {
    final header = readPe6(file(dir)).header!;
    expect(
      (header.clientName, header.clientAddress, header.clientZip),
      ('Jan Testowy', 'Polna 1', '00-001'),
    );
    expect(header.clientCity, 'Przykładowo');
    expect(header.norms, ['Ustawa A']);

    final p = Protocol();
    final items = pe6Items(app, p, header);
    final norms = items.singleWhere((i) => i.label.startsWith('Normy'));
    expect(norms.selected, isFalse);
    for (final item in items.where((i) => i.selected)) {
      await item.apply();
    }
    expect(app.clients.byId(p.clientId)?.title, 'Jan Testowy');
    expect(
      (p.number, p.conditions, p.nextDate),
      ('AB/7', 'Sucho', '03.02.2030'),
    );
    expect(DateTime.fromMillisecondsSinceEpoch(p.createdAt).year, 2025);
    expect((p.inspector, p.text('inspectorCert')), ('Adam Pierwszy', 'E/1'));
    expect((p.supervisor, p.meter), ('Ewa Druga', 'Sonel MPI-520'));
    expect(p.text('meterSerial'), 'XX0001');
    final files = ProtocolFiles(app.directory);
    expect(files.scan('E').readAsStringSync(), '%PDF-pierwszy');
    expect(files.scan('D').readAsStringSync(), '%PDF-druga');
    expect(files.scan('W').readAsStringSync(), '%PDF-miernik');

    // drugi import: ten sam klient, nic do powtórzenia
    final again = pe6Items(app, p, header);
    expect(again.map((i) => i.label), ['Normy i akty prawne']);
    final other = Protocol();
    await pe6Items(app, other, header).first.apply();
    expect(other.clientId, p.clientId);
    expect(app.clients.all(), hasLength(1));
  });

  test('inna osoba domyślna i zaczęty protokół zostają', () async {
    app.settings.set('proto.inspector', 'Ktoś Inny');
    final header = readPe6(file(dir)).header!;
    final p = Protocol(inspector: 'Ktoś Inny', number: '5')
      ..circuits.add(Circuit(id: 'x'));
    final items = pe6Items(app, p, header);
    bool chosen(String label) =>
        items.singleWhere((i) => i.label == label).selected;
    expect((chosen('Numer protokołu'), chosen('Pomiarowiec')), (false, false));
    expect(chosen('Sprawdzający'), isTrue);
    expect(items.any((i) => i.label == 'Data pomiarów'), isFalse);

    await items.singleWhere((i) => i.label == 'Pomiarowiec').apply();
    expect(app.settings.get('proto.inspector'), 'Ktoś Inny');
    expect(people(app, 'inspector').map((x) => x.name), [
      'Ktoś Inny',
      'Adam Pierwszy',
    ]);
    final files = ProtocolFiles(app.directory);
    expect(
      files.scan('E', personScan('inspector', 'Adam Pierwszy')).existsSync(),
      isTrue,
    );
    expect(files.scan('E').existsSync(), isFalse);
  });
}
