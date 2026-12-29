import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/core/util/legal.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/core/util/pdf_job.dart';

/// Na PDF nie trafiają ceny zakupu.
Future<Uint8List> buildQuotePdf({
  required Quote quote,
  required Client? client,
  required String Function(String) setting,
  required ByteData regular,
  required ByteData bold,
  Uint8List? logo,
  Report? progress,
  int paid = 0,
  bool proForma = false,
}) async {
  progress?.call(.1);
  // pusta stopka liczy strony: raz przy układaniu i raz przy rysowaniu
  var pages = 0, painted = 0, laidOut = false;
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

  pw.Widget lines(String title, List<List<String>> data) =>
      pw.TableHelper.fromTextArray(
        headers: [title, 'Ilość', 'Cena netto', 'Wartość netto'],
        data: data,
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

  pw.Widget table(ItemKind kind) => lines(kind.label, [
    for (final l in quote.linesOf(kind))
      [
        l.name,
        '${formatQty(l.qty)} ${l.unit}',
        formatMoney(l.price),
        formatMoney(l.value),
      ],
  ]);

  // przy rabacie klient widzi, których kosztów on nie obejmuje
  pw.Widget costTable() => lines('Koszty dodatkowe', [
    for (final l in quote.costs)
      [
        quote.discount > 0 && !l.isDiscountedCost
            ? '${l.name} (bez rabatu)'
            : l.name,
        formatQty(l.qty),
        formatMoney(l.price),
        formatMoney(l.value),
      ],
  ]);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: 100,
      footer: (_) {
        if (!laidOut) {
          pages++;
        } else if (pages > 0) {
          progress?.call(.5 + .45 * min(1, ++painted / pages));
        }
        return pw.SizedBox();
      },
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
          proForma
              ? 'Faktura pro forma PF-${d.year}-${quote.id.substring(0, 6)}'
              : 'Wycena z dnia $date',
          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
        ),
        if (proForma) ...[
          pw.Text('Data: $date'),
          pw.Text(
            'Dokument informacyjny, nie jest fakturą VAT.',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ],
        if (quote.title.isNotEmpty) pw.Text(quote.title),
        if (client != null)
          pw.Text(
            [
              if (client.name.isNotEmpty)
                '${proForma ? 'Nabywca' : 'Klient'}: ${client.name}',
              if (client.company && client.nip.isNotEmpty) 'NIP ${client.nip}',
              client.fullAddress,
              client.phone,
            ].where((s) => s.isNotEmpty).join(', '),
          ),
        for (final k in ItemKind.values)
          if (quote.linesOf(k).isNotEmpty) ...[
            pw.SizedBox(height: 12),
            table(k),
          ],
        if (quote.costs.isNotEmpty) ...[pw.SizedBox(height: 12), costTable()],
        pw.SizedBox(height: 14),
        if (quote.labor > 0) row('Robocizna netto', formatMoney(quote.labor)),
        if (quote.extra > 0)
          row('Koszty dodatkowe netto', formatMoney(quote.extra)),
        if (quote.discount > 0)
          row(
            quote.discountBase > quote.labor ? 'Rabat' : 'Rabat na robociznę',
            formatMoney(-quote.discount),
          ),
        if (quote.material > 0)
          row('Materiały netto', formatMoney(quote.material)),
        row('Razem netto', formatMoney(quote.net)),
        row('VAT ${quote.vatLabel}', formatMoney(quote.vatValue)),
        row('Razem brutto', formatMoney(quote.gross), strong: true),
        if (paid > 0) ...[
          row('Wpłacono', formatMoney(-paid)),
          row(
            paid > quote.gross ? 'Nadpłata' : 'Pozostaje do zapłaty',
            formatMoney((quote.gross - paid).abs()),
            strong: true,
          ),
        ],
        if (quote.vat == 0 && setting('vat_basis').isNotEmpty)
          pw.Text('Zwolnienie z VAT: ${setting('vat_basis')}'),
        if (proForma && setting('bank').isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.Text('Konto do wpłaty: ${setting('bank')}'),
        ],
        if (setting('footer').isNotEmpty) ...[
          pw.SizedBox(height: 20),
          pw.Text(setting('footer')),
        ],
        if (quote.signed case final sign? when !proForma) ...[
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
  laidOut = true;
  progress?.call(.5);
  final bytes = await doc.save();
  progress?.call(1);
  return bytes;
}

/// To samo co [buildQuotePdf], jako praca dla osobnego wątku.
PdfJob quotePdfJob({
  required Quote quote,
  required Client? client,
  required Map<String, String> settings,
  required ByteData regular,
  required ByteData bold,
  required Uint8List? logo,
  int paid = 0,
  bool proForma = false,
}) =>
    (report) => buildQuotePdf(
      quote: quote,
      client: client,
      setting: (key) => settings[key] ?? '',
      regular: regular,
      bold: bold,
      logo: logo,
      progress: report,
      paid: paid,
      proForma: proForma,
    );
