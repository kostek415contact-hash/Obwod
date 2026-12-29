import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/ui/qr_code.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/sticker.dart';
import 'package:obwod/modules/protocols/ui/protocol_qr.dart';

Protocol sample() =>
    Protocol(number: '7/2026', nextDate: '29.12.2031', title: 'Przykład');

void main() {
  test('naklejka powstaje', () async {
    font(String f) =>
        File('assets/fonts/$f').readAsBytesSync().buffer.asByteData();
    final pdf = await buildProtocolSticker(
      protocol: sample(),
      date: '29.12.2026',
      company: 'Przykładowy Elektryk',
      phone: '000 000 000',
      regular: font('DejaVuSans.ttf'),
      bold: font('DejaVuSans-Bold.ttf'),
    );
    if (Platform.environment['PDF_OUT'] case final dir?) {
      File('$dir/naklejka.pdf').writeAsBytesSync(pdf);
    }
    expect(pdf.length, greaterThan(1000));
  });

  testWidgets('okno z kodem mieści się na telefonie', (t) async {
    t.view.physicalSize = const Size(360, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showProtocolQr(context, app, sample()),
            child: const Text('otwórz'),
          ),
        ),
      ),
    );
    await t.tap(find.text('otwórz'));
    await t.pumpAndSettle();
    expect(find.byType(QrCode), findsOneWidget);
    expect(find.text('Naklejka PDF'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
