import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/ui/progress_dialog.dart';
import 'package:obwod/core/util/pdf_job.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/quotes/pdf/quote_pdf.dart';

ByteData font(String name) =>
    ByteData.sublistView(File('assets/fonts/$name.ttf').readAsBytesSync());

/// Uruchamia pracę w osobnym wątku i sprawdza zgłaszany postęp.
Future<void> check(PdfJob job) async {
  final steps = <double>[];
  final bytes = await inBackground(job, steps.add);
  await Future<void>.delayed(const Duration(milliseconds: 50));
  expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  expect(steps.length, greaterThan(3));
  expect(steps, orderedEquals([...steps]..sort()));
  expect(steps.last, 1);
}

void main() {
  final client = Client(name: 'Klient Testowy');

  test('PDF protokołu w osobnym wątku zgłasza postęp', () async {
    final protocol = Protocol(network: 'TN-S');
    for (var i = 0; i < 60; i++) {
      protocol.circuits.add(Circuit(name: 'Obwód $i', amps: 16)..zs = 1.2);
    }
    await check(
      protocolPdfJob(
        protocol: protocol,
        client: client,
        settings: {'company': 'Firma'},
        regular: font('DejaVuSans'),
        bold: font('DejaVuSans-Bold'),
        logo: null,
        attachments: const [],
      ),
    );
  });

  test('PDF wyceny w osobnym wątku zgłasza postęp', () async {
    await check(
      quotePdfJob(
        quote: Quote(title: 'Test'),
        client: client,
        settings: {'company': 'Firma'},
        regular: font('DejaVuSans'),
        bold: font('DejaVuSans-Bold'),
        logo: null,
      ),
    );
  });

  testWidgets('okno postępu pokazuje procenty i znika', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    late Report report;
    var finish = false;
    final result = withProgress(context, 'Tworzę PDF…', (r) async {
      report = r;
      while (!finish) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return 7;
    });
    await tester.pump();
    report(.42);
    report(.2); // nie cofa się
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Tworzę PDF… 42%'), findsOneWidget);
    finish = true;
    await tester.pumpAndSettle();
    expect(await result, 7);
    expect(find.byType(ProgressBox), findsNothing);
  });
}
