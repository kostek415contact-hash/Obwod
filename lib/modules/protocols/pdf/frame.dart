import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/core/version.dart';
import 'package:obwod/modules/protocols/data/code.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

import 'package:obwod/modules/protocols/pdf/context.dart';

pw.Widget pageFooter(PdfContext x, pw.Context c) {
  final number = x.number;
  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 6),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            'Obwód $appVersion',
            style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
          ),
        ),
        pw.Text('$number     ${c.pageNumber}/${c.pagesCount}', style: small),
      ],
    ),
  );
}

pw.Widget pageHeader(PdfContext x) {
  final contact = x.contact;
  final date = x.date;
  final number = x.number;
  final place = x.place;
  final company = x.company;
  final people = x.people;
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 10),
    padding: const pw.EdgeInsets.only(bottom: 3),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(width: 2)),
    ),
    child: pw.Column(
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                number,
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Text('Data pomiarów: $date', style: small),
          ],
        ),
        for (final line in [
          'Wykonawca pomiarów: ${[company, ...contact].where((s) => s.isNotEmpty).join('; ')}',
          if (people.isNotEmpty) 'Pomiarowcy: $people',
          'Miejsce przeprowadzenia pomiarów: ${place.replaceAll('\n', ', ')}',
        ])
          pw.Text(line, style: small, textAlign: pw.TextAlign.center),
      ],
    ),
  );
}

/// Kod QR protokołu z podpisem, co z nim zrobić.
pw.Widget protocolQr(PdfContext x) => pw.Column(
  mainAxisSize: pw.MainAxisSize.min,
  children: [
    pw.BarcodeWidget(
      barcode: pw.Barcode.qrCode(
        errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
      ),
      data: protocolCode(x.protocol, date: x.date),
      width: 80,
      height: 80,
      drawText: false,
    ),
    pw.SizedBox(height: 2),
    pw.Text('Kod protokołu', style: small),
  ],
);

/// Strona tytułowa i orzeczenie.
void addCoverPages(PdfContext x) {
  final contact = x.contact;
  final protocol = x.protocol;
  final client = x.client;
  final doc = x.doc;
  final date = x.date;
  final number = x.number;
  final image = x.image;
  final next = x.next;
  final place = x.place;
  final company = x.company;
  final box = x.box;
  final labelled = x.labelled;
  final check = x.check;
  void cover(pw.Widget child) => doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      build: (c) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Expanded(child: child),
          pageFooter(x, c),
        ],
      ),
    ),
  );

  // strona tytułowa
  cover(
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.SizedBox(
          height: 170,
          child: image == null
              ? pw.Center(
                  child: pw.Text(
                    company,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 26,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                )
              : pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
        ),
        pw.SizedBox(height: 12),
        pw.Divider(thickness: 1),
        pw.Center(child: pw.Text(protocol.inspector, style: normal)),
        pw.SizedBox(height: 110),
        pw.Center(
          child: pw.Text(
            'Protokół z pomiarów ochronnych',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Center(child: pw.Text(number, style: normal)),
        pw.Spacer(),
        pw.Divider(thickness: 1),
        pw.Text('Miejsce przeprowadzenia pomiarów:', style: strong),
        pw.Text(place, style: normal),
        pw.SizedBox(height: 4),
        pw.Text('Data pomiarów:', style: strong),
        pw.Text(date, style: normal),
        pw.Align(alignment: pw.Alignment.centerRight, child: protocolQr(x)),
      ],
    ),
  );

  // orzeczenie
  cover(
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 170,
              height: 80,
              child: image == null
                  ? null
                  : pw.Image(
                      image,
                      fit: pw.BoxFit.contain,
                      alignment: pw.Alignment.topLeft,
                    ),
            ),
            pw.SizedBox(width: 16),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Wykonawca pomiarów:', style: strong),
                  for (final line in [company, ...contact])
                    pw.Text(line, style: normal),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 30),
        box(
          pw.Center(
            child: pw.Text('Protokół z pomiarów ochronnych', style: strong),
          ),
        ),
        pw.SizedBox(height: 12),
        pw.Center(
          child: pw.Text(
            number,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 28),
        box(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Zleceniodawca:', style: strong),
              pw.Text(
                [
                  client?.name ?? '',
                  client?.phone ?? '',
                ].where((s) => s.isNotEmpty).join(', '),
                style: normal,
              ),
            ],
          ),
        ),
        box(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Miejsce przeprowadzenia pomiarów:', style: strong),
              pw.Text(place, style: normal),
            ],
          ),
        ),
        box(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                children: [
                  pw.Expanded(
                    child: labelled(
                      'Rodzaj pomiarów',
                      'Badania ${protocol.testKind}',
                    ),
                  ),
                  pw.Expanded(child: labelled('Pogoda', protocol.conditions)),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Row(
                children: [
                  pw.Expanded(child: labelled('Data pomiarów', date)),
                  pw.Expanded(
                    child: labelled('Data następnych pomiarów', next),
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.Text('Instalacja:', style: strong),
              pw.SizedBox(height: 3),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  for (final k in installations)
                    check(
                      '${k[0].toUpperCase()}${k.substring(1)}',
                      protocol.installation == k,
                    ),
                ],
              ),
            ],
          ),
        ),
        box(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Orzeczenie:', style: strong),
              pw.SizedBox(height: 10),
              pw.Text(switch (protocol.verdict) {
                Verdict.ok => 'Instalacja nadaje się do eksploatacji',
                Verdict.fail => 'Instalacja NIE nadaje się do eksploatacji do czasu usunięcia usterek',
                Verdict.incomplete =>
                  'Brak orzeczenia: dane pomiarowe są niepełne',
              }, style: normal),
              if (protocol.text('verdictNote').isNotEmpty) ...[
                pw.SizedBox(height: 6),
                pw.Text(protocol.text('verdictNote'), style: normal),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
