import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/legal.dart';
import 'boards.dart';

/// Rozmiary naklejki na drzwiczki.
const labelFormats = {
  'A4': PdfPageFormat.a4,
  'A5': PdfPageFormat.a5,
  'A6': PdfPageFormat.a6,
};

/// Treść kodu QR: zwykły tekst, który odczyta aparat w każdym telefonie.
/// Bez danych klienta, bo naklejkę widzi każdy, kto otworzy drzwiczki.
String labelText(Board board, {String company = '', String date = ''}) {
  final marks = board.labels;
  String build(int longest) => [
    ['Rozdzielnica ${board.name}', date].where((s) => s.isNotEmpty).join(', '),
    if (company.isNotEmpty) company,
    for (final d in board.ordered)
      [
        marks[d.id]!,
        if (d.isCircuit) '${d.type}${_amps(d)}',
        if (d.name.length > longest) d.name.substring(0, longest) else d.name,
        if (marks[d.rcdId] case final rcd?) '($rcd)',
      ].where((s) => s.isNotEmpty).join(' '),
  ].join('\n');
  final full = build(1000);
  return utf8.encode(full).length <= 1500 ? full : build(16);
}

String _amps(Device d) {
  final a = d.amps;
  if (a == null) return '';
  return a == a.roundToDouble() ? '${a.round()}' : '$a'.replaceAll('.', ',');
}

/// Naklejka na drzwiczki: tabelka aparatów i kod QR z tym samym opisem.
Future<Uint8List> buildLabelPdf({
  required Board board,
  required PdfPageFormat format,
  required ByteData regular,
  required ByteData bold,
  String company = '',
  String date = '',
}) {
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ),
  );
  final marks = board.labels;
  final small = format.width < PdfPageFormat.a5.width;
  final size = small ? 7.0 : 9.0;
  final qr = labelText(board, company: company, date: date);
  // więcej bajtów kod QR nie pomieści
  final fits = utf8.encode(qr).length <= 2300;
  final side =
      (format.width == PdfPageFormat.a4.width ? 62 : 52) * PdfPageFormat.mm;
  doc.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(8 * PdfPageFormat.mm),
      build: (context) => [
        pw.Text(
          'Rozdzielnica ${board.name}',
          style: pw.TextStyle(
            fontSize: size + 6,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Text(
          [company, date].where((s) => s.isNotEmpty).join(' · '),
          style: pw.TextStyle(fontSize: size),
        ),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: ['Ozn.', 'Obwód', 'Aparat', 'Za'],
          data: [
            for (final d in board.ordered)
              [marks[d.id]!, d.name, d.spec, marks[d.rcdId] ?? ''],
          ],
          border: pw.TableBorder.all(width: .5),
          cellStyle: pw.TextStyle(fontSize: size),
          headerStyle: pw.TextStyle(
            fontSize: size,
            fontWeight: pw.FontWeight.bold,
          ),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          cellPadding: const pw.EdgeInsets.all(2),
          columnWidths: {
            0: const pw.FlexColumnWidth(1.3),
            1: const pw.FlexColumnWidth(4),
            2: const pw.FlexColumnWidth(4),
            3: const pw.FlexColumnWidth(1.3),
          },
        ),
        pw.SizedBox(height: 6),
        for (final note in labelNotes(rcd: board.devices.any((d) => d.hasRcd)))
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Text(note, style: pw.TextStyle(fontSize: size - 1)),
          ),
        pw.SizedBox(height: 6),
        if (fits)
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(
                errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
              ),
              data: qr,
              width: side,
              height: side,
              drawText: false,
            ),
          )
        else
          pw.Text(
            'Opis jest za długi na kod QR.',
            style: pw.TextStyle(fontSize: size),
          ),
      ],
    ),
  );
  return doc.save();
}
