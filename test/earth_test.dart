import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';

import 'support/nav.dart';

Survey get earth => surveys.firstWhere((s) => s.id == 'earth');

void main() {
  test('R = RE × Kp, ocena i nowy wiersz bez odczytu', () {
    final p = Protocol()..forms['earth'] = '1';
    expect(p.verdict, Verdict.incomplete);
    final a = addEarthRow(p, 'b')
      ..set('r', '7,5')
      ..set('kp', '1,2')
      ..set('ra', '10');
    expect(a.corrected, closeTo(9, 0.001));
    expect(p.verdict, Verdict.ok);
    final b = addEarthRow(p, 'a');
    expect([b.get('kp'), b.get('ra'), b.get('r')], ['1,2', '10', '']);
    expect([for (final r in earthRows(p)) r.id], ['b', 'a']);
    expect(p.verdict, Verdict.incomplete);
    b.set('r', '9');
    expect(p.verdict, Verdict.fail);
    expect(surveyFaults(p).single, contains('Uziom 2'));
  });

  test('Kp z rodzaju uziomu i stanu gruntu', () {
    final p = Protocol()..forms['earth'] = '1';
    final r = addEarthRow(p, 'a')
      ..set('typ', 'poziomy')
      ..set('r', '5')
      ..set('ra', '10');
    expect(r.verdict, Verdict.incomplete);
    p.forms['earth.soil'] = 'suchy';
    expect([r.kp, r.corrected], ['1,4', 7.0]);
    p.forms['earth.soil'] = 'mokry';
    expect([r.kp, r.verdict], ['3,0', Verdict.fail]);
    r.set('kp', '1,5');
    expect(r.verdict, Verdict.ok);
    expect(tableKp('mieszany', 'suchy'), '');
  });

  test('uziom fundamentowy: Kp tylko na wyraźny wybór', () {
    final p = Protocol()
      ..forms['earth'] = '1'
      ..forms['earth.soil'] = 'suchy';
    final r = addEarthRow(p, 'a')..set('typ', 'fundamentowy');
    expect(r.kp, '');
    r.set('jak', '1');
    expect(r.kp, '1,4');
    p.forms['earth.soil'] = 'mokry';
    expect(r.kp, '3,0');
  });

  test('ciągłość: ocena dopiero po przyjęciu granicy', () {
    final p = Protocol();
    final c = Circuit(pe: 1.4);
    expect(p.assessCircuit(c).continuity, isNull);
    p.forms['limit.pe'] = '1';
    expect(p.assessCircuit(c).continuity, Verdict.fail);
    expect(p.assessCircuit(c).problems.join(), contains('przewodu ochronnego'));
    p.forms['limit.pe'] = '2';
    expect(p.assessCircuit(c).continuity, Verdict.ok);
    expect(p.assessCircuit(Circuit()).continuity, isNull);
  });

  test('kable: pary według żył i ocena', () {
    final p = Protocol()..forms['cables'] = '1';
    final a = addCableRow(p, 'a');
    expect(a.pairs.length, 10);
    a.set('zyly', '4');
    expect(a.pairs.length, 6);
    a.set('zyly', '3');
    for (final pair in a.pairs) {
      a.set(pair, '>999');
    }
    expect(p.verdict, Verdict.ok);
    a.set('L-PE', '0,4');
    expect(p.verdict, Verdict.fail);
    expect(surveyFaults(p).single, contains('Kabel 1'));
    expect(addCableRow(p, 'b').get('L-PE'), '');
    a.remove();
    expect(cableRows(p).length, 1);
  });

  test('PDF z uziomami', () async {
    final p = Protocol(number: '1')..forms['earth'] = '1';
    addEarthRow(p, 'a')
      ..set('name', 'Uziom otokowy')
      ..set('r', '7')
      ..set('kp', '1,4')
      ..set('ra', '10');
    p.forms
      ..['cables'] = '1'
      ..['earth.soil'] = 'wilgotny';
    addCableRow(p, 'k')
      ..set('name', 'ZK - RG')
      ..set('typ', 'YKY 5x10')
      ..set('L1-PE', '500');
    p.forms['limit.pe'] = '1';
    p.circuits.add(Circuit(name: 'Gniazdo kuchnia', pe: 0.4));
    ByteData font(String name) =>
        File('assets/fonts/$name').readAsBytesSync().buffer.asByteData();
    final pdf = await buildProtocolPdf(
      protocol: p,
      client: null,
      setting: (_) => '',
      regular: font('DejaVuSans.ttf'),
      bold: font('DejaVuSans-Bold.ttf'),
    );
    expect(pdf.length, greaterThan(10000));
    if (Platform.environment['PDF_OUT'] case final dir?) {
      File('$dir/uziom.pdf').writeAsBytesSync(pdf);
    }
  });

  for (final size in const [Size(360, 740), Size(1280, 800)]) {
    testWidgets('uziom na ekranie ${size.width.toInt()}', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      await t.pumpWidget(ObwodApp(app));
      await openModule(t, 'Protokoły');
      await t.tap(find.text('Nowy protokół'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.textContaining('4. Inne pomiary'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('4. Inne pomiary'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj badanie'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text(earth.title));
      await t.pumpAndSettle();
      await t.tap(find.text(earth.title));
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj uziom'));
      await t.pumpAndSettle();
      for (final (label, value) in [
        ('RE [Ω]', '8'),
        ('Kp', '1,5'),
        ('Ra [Ω]', '10'),
      ]) {
        await t.enterText(find.widgetWithText(TextFormField, label), value);
        await t.pumpAndSettle();
      }
      expect(find.textContaining('= 12 Ω'), findsOneWidget);
      expect(app.protocols.all().single.verdict, Verdict.fail);
    });
  }
}
