import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/merge.dart';

import 'support/nav.dart';

Survey survey(String id) => surveys.firstWhere((s) => s.id == id);

void main() {
  test('klucze badań i punktów są niepowtarzalne', () {
    expect({for (final s in surveys) s.id}.length, surveys.length);
    for (final s in surveys) {
      final keys = [
        for (final i in s.items) i.$1,
        for (final f in s.fields) f.key,
      ];
      expect(keys.toSet().length, keys.length, reason: s.id);
      // „remarks” i „own” są zajęte przez ekran listy
      expect(keys, isNot(contains('remarks')));
    }
  });

  test('ocena, braki, usterki i zapis', () {
    final db = openDatabase(null);
    final repo = ProtocolRepo(db);
    final p = Protocol(title: 'x');
    expect(p.verdict, Verdict.incomplete);
    p.forms['visual'] = '1';
    final s = survey('visual');
    expect(unrated(p, s), s.items.length);
    expect(gaps(p).map((g) => g.text).join(), contains('nieocenione'));
    for (final (id, _) in s.items) {
      p.forms['visual.$id'] = 'C';
    }
    expect(surveyVerdict(p, s), Verdict.ok);
    // same oględziny nie wystarczą na orzeczenie
    expect(p.verdict, Verdict.incomplete);
    p.circuits.add(Circuit(amps: 16, zs: 1, riso: 500));
    expect(p.verdict, Verdict.ok);
    p.forms['visual.barwy'] = 'NC';
    p.forms['visual.barwy.n'] = 'brak niebieskiego';
    expect(p.verdict, Verdict.fail);
    expect(faults(p).single, contains('brak niebieskiego'));
    p.forms['visual.own.a1'] = 'Własny';
    expect(surveyItems(p, s).last.$2, 'Własny');
    expect(unrated(p, s), 1);

    repo.save(p);
    expect(repo.all().single.forms, p.forms);
  });

  test('terminy wzorcowania i uprawnień', () {
    final p = Protocol(createdAt: DateTime(2026, 12, 28).millisecondsSinceEpoch)
      ..extra['meterCalibration'] = '27.12.2026'
      ..extra['inspectorValid'] = '28.12.2026';
    final text = gaps(p).map((g) => g.text).join('|');
    expect(text, contains('wzorcowania'));
    expect(text, isNot(contains('wykonującego wygasły')));
  });

  test('synchronizacja łączy badania z dwóch urządzeń', () {
    Doc doc(Map<String, String>? forms) => Doc({
      'title': 't',
      'data': jsonEncode({'circuits': [], 'forms': ?forms}),
    });
    Map<String, dynamic> merged(Doc base, Doc a, Doc b) =>
        jsonDecode(
              mergeDocs('protocol', base, a, b)!.data['data'] as String,
            )['forms']
            as Map<String, dynamic>;
    expect(merged(doc(null), doc({'visual': '1'}), doc({'supply': '1'})), {
      'visual': '1',
      'supply': '1',
    });
    expect(
      merged(
        doc({'visual': '1'}),
        doc({'visual': '1', 'visual.pe': 'C'}),
        doc({'visual': '1', 'visual.spd': 'NC'}),
      ),
      {'visual': '1', 'visual.pe': 'C', 'visual.spd': 'NC'},
    );
  });

  test('PDF: same badania oraz badania z punktami', () async {
    ByteData font(String name) =>
        File('assets/fonts/$name').readAsBytesSync().buffer.asByteData();
    final p = Protocol(title: 'x');
    for (final s in surveys) {
      p.forms[s.id] = '1';
      for (final (id, _) in s.items) {
        p.forms['${s.id}.$id'] = 'C';
      }
      for (final f in s.fields) {
        p.forms['${s.id}.${f.key}'] = 'wartość ' * (f.lines * 5);
      }
    }
    p.extra['verdictNote'] = 'Dopisek.';
    for (final withPoint in [false, true]) {
      if (withPoint) p.circuits.add(Circuit(amps: 16, zs: 1, riso: 500));
      final pdf = await buildProtocolPdf(
        protocol: p,
        client: null,
        setting: (_) => '',
        regular: font('DejaVuSans.ttf'),
        bold: font('DejaVuSans-Bold.ttf'),
      );
      expect(pdf.length, greaterThan(10000));
      if (Platform.environment['PDF_OUT'] case final dir? when withPoint) {
        File('$dir/protokol.pdf').writeAsBytesSync(pdf);
      }
    }
  });

  for (final size in const [Size(360, 740), Size(1280, 800)]) {
    testWidgets('dodanie badania, ekran ${size.width.toInt()}', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      await t.pumpWidget(ObwodApp(app));
      await openModule(t, 'Protokoły');
      await newProtocol(t);
      await t.pumpAndSettle();
      await t.ensureVisible(protocolStep('Oględziny'));
      await t.pumpAndSettle();
      await t.tap(protocolStep('Oględziny'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj oględziny'));
      await t.pumpAndSettle();
      await t.tap(find.text('Oględziny instalacji odgromowej i uziomów'));
      await t.pumpAndSettle();
      await t.tap(find.text('Pozostałe: zgodne'));
      await t.pumpAndSettle();
      var p = app.protocols.all().single;
      expect(surveyVerdict(p, survey('lightningVisual')), Verdict.ok);
      await t.ensureVisible(find.byTooltip('Uwaga do punktu 2'));
      await t.tap(find.byTooltip('Uwaga do punktu 2'));
      await t.pumpAndSettle();
      final note = find.widgetWithText(TextFormField, 'Uwaga');
      await t.ensureVisible(note);
      await t.enterText(note, 'skorodowany');
      // na szerokim ekranie badanie stoi obok listy, bez osobnego okna
      if (size.width < 1000) await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('wszystko zgodne'), findsOneWidget);

      await t.ensureVisible(protocolStep('Inne pomiary'));
      await t.pumpAndSettle();
      await t.tap(protocolStep('Inne pomiary'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dodaj badanie'));
      await t.pumpAndSettle();
      final card = find.text('Metryka urządzenia piorunochronnego');
      await t.ensureVisible(card);
      await t.tap(card);
      await t.pumpAndSettle();
      final brick = find.text('murowane');
      await t.ensureVisible(brick);
      await t.pumpAndSettle();
      await t.tap(brick);
      await t.pumpAndSettle();
      p = app.protocols.all().single;
      expect(p.forms['card.sciany'], 'murowane');
      expect(p.forms['lightningVisual.odprowadzajace.n'], 'skorodowany');
      expect(t.takeException(), isNull);
      if (size.width < 1000) await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Usuń badanie').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Tak'));
      await t.pumpAndSettle();
      expect(
        app.protocols.all().single.forms.keys,
        everyElement(startsWith('lightningVisual')),
      );
    });
  }
}
