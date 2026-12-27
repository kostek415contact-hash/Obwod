import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/legal.dart';
import '../../core/money.dart';
import '../clients/clients.dart';
import '../pricelist/pricelist.dart';
import 'quotes.dart';

/// Na PDF nie trafiają ceny zakupu.
Future<Uint8List> buildQuotePdf({
  required Quote quote,
  required Client? client,
  required String Function(String) setting,
  required ByteData regular,
  required ByteData bold,
  Uint8List? logo,
}) async {
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ),
  );
  final d = DateTime.fromMillisecondsSinceEpoch(quote.createdAt);
  final date =
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold);

  pw.Widget row(String a, String b, {bool strong = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.end,
      children: [
        pw.Text(a, style: strong ? boldStyle : null),
        pw.SizedBox(
          width: 110,
          child: pw.Text(
            b,
            textAlign: pw.TextAlign.right,
            style: strong ? boldStyle : null,
          ),
        ),
      ],
    ),
  );

  pw.Widget table(ItemKind kind) => pw.TableHelper.fromTextArray(
    headers: [kind.label, 'Ilość', 'Cena netto', 'Wartość netto'],
    data: [
      for (final l in quote.lines.where((l) => l.kind == kind))
        [
          l.name,
          '${formatQty(l.qty)} ${l.unit}',
          formatMoney(l.price),
          formatMoney(l.value),
        ],
    ],
    headerStyle: boldStyle,
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
    columnWidths: const {
      0: pw.FlexColumnWidth(4),
      1: pw.FlexColumnWidth(1.4),
      2: pw.FlexColumnWidth(1.6),
      3: pw.FlexColumnWidth(1.8),
    },
    cellAlignments: const {
      1: pw.Alignment.centerRight,
      2: pw.Alignment.centerRight,
      3: pw.Alignment.centerRight,
    },
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: 100,
      build: (_) => [
        if (logo != null)
          pw.Container(
            height: 60,
            alignment: pw.Alignment.centerLeft,
            margin: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Image(pw.MemoryImage(logo), fit: pw.BoxFit.contain),
          ),
        for (final k in ['company', 'address'])
          if (setting(k).isNotEmpty) pw.Text(setting(k)),
        if (setting('nip').isNotEmpty) pw.Text('NIP: ${setting('nip')}'),
        if (setting('phone').isNotEmpty) pw.Text('tel. ${setting('phone')}'),
        if (setting('email').isNotEmpty) pw.Text(setting('email')),
        pw.SizedBox(height: 16),
        pw.Text(
          'Wycena z dnia $date',
          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
        ),
        if (quote.title.isNotEmpty) pw.Text(quote.title),
        if (client != null)
          pw.Text(
            [
              'Klient: ${client.name}',
              client.address,
              client.phone,
            ].where((s) => s.isNotEmpty).join(', '),
          ),
        for (final k in ItemKind.values)
          if (quote.lines.any((l) => l.kind == k)) ...[
            pw.SizedBox(height: 12),
            table(k),
          ],
        pw.SizedBox(height: 14),
        if (quote.labor > 0) row('Robocizna netto', formatMoney(quote.labor)),
        if (quote.discount > 0)
          row('Rabat na robociznę', formatMoney(-quote.discount)),
        if (quote.material > 0)
          row('Materiały netto', formatMoney(quote.material)),
        row('Razem netto', formatMoney(quote.net)),
        row('VAT ${quote.vat}%', formatMoney(quote.vatValue)),
        row('Razem brutto', formatMoney(quote.gross), strong: true),
        if (setting('footer').isNotEmpty) ...[
          pw.SizedBox(height: 20),
          pw.Text(setting('footer')),
        ],
        if (quote.signed case final sign?) ...[
          pw.SizedBox(height: 20),
          pw.Text('Zaakceptował(a): ${sign.name}, ${sign.date}'),
          pw.SizedBox(
            width: 200,
            height: 100,
            child: pw.SvgImage(svg: sign.svg),
          ),
          pw.Text(quoteSignatureScope, style: const pw.TextStyle(fontSize: 8)),
          pw.Text(
            privacyNotice(
              [
                setting('company'),
                setting('address'),
              ].where((s) => s.isNotEmpty).join(', '),
              'akceptacji wyceny',
            ),
            style: const pw.TextStyle(fontSize: 8),
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
