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

void main() {
  test('silnik: wymaganie zależy od trybu, ręczne wygrywa', () {
    final p = Protocol()..forms['motors'] = '1';
    final r = addMachineRow(p, 'motors', 'a');
    expect([r.required, r.pairs.length, r.voltage], ['5', 1, '500']);
    r.set('UVW-PE', '2');
    expect(r.verdict, Verdict.fail);
    r.set('tryb', 'okresowe');
    expect([r.required, r.verdict], ['0,4', Verdict.ok]);
    r.set('ra', '3');
    expect(r.verdict, Verdict.fail);
    expect(surveyFaults(p).single, contains('Silnik 1'));
    final next = addMachineRow(p, 'motors', 'b');
    expect([next.get('tryb'), next.get('UVW-PE')], ['okresowe', '']);
  });

  test('styczniki i transformatory: pary i wymaganie', () {
    final p = Protocol()
      ..forms['switches'] = '1'
      ..forms['transformers'] = '1';
    final s = addMachineRow(p, 'switches', 'a');
    expect(s.pairs.length, 10);
    s.set('rodzaj', 'wylacznik');
    expect(s.pairs.length, 9);
    final t = addMachineRow(p, 'transformers', 't')..set('rodzaj', 'olejowy');
    for (final pair in t.pairs) {
      t.set(pair, '>999');
    }
    expect([t.required, t.verdict], ['', Verdict.incomplete]);
    t.set('rodzaj', 'suchy10');
    expect([t.required, t.voltage, t.verdict], ['15', '2500', Verdict.ok]);
  });

  test('PDF z urządzeniami', () async {
    final p = Protocol(number: '1');
    for (final survey in machineKinds.keys) {
      p.forms[survey] = '1';
      addMachineRow(p, survey, 'x').set('name', 'Urządzenie testowe');
    }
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
      File('$dir/maszyny.pdf').writeAsBytesSync(pdf);
    }
  });

  for (final size in const [Size(360, 740), Size(1280, 800)]) {
    testWidgets('silnik na ekranie ${size.width.toInt()}', (t) async {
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
      final title = find.text('Izolacja silników');
      await t.ensureVisible(title);
      await t.pumpAndSettle();
      await t.tap(title);
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj: silnik'));
      await t.pumpAndSettle();
      // na szerokim ekranie to komórka arkusza bez etykiety
      final field = size.width >= 900
          ? find.byWidgetPredicate((w) => '${w.key}'.contains('.UVW-PE#'))
          : find.widgetWithText(TextFormField, 'UVW-PE');
      await t.ensureVisible(field);
      await t.enterText(field, '100');
      await t.pumpAndSettle();
      expect(app.protocols.all().single.verdict, Verdict.ok);
    });
  }
}
