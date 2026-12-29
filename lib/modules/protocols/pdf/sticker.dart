import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/protocols/data/code.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Naklejka 90 × 50 mm do rozdzielnicy, w ramce do wycięcia z kartki A4.
Future<Uint8List> buildProtocolSticker({
  required Protocol protocol,
  required String date,
  required String company,
  required String phone,
  required ByteData regular,
  required ByteData bold,
}) {
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ),
  );
  const small = pw.TextStyle(fontSize: 8);
  final strong = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      build: (_) => pw.Align(
        alignment: pw.Alignment.topLeft,
        child: pw.Container(
          width: 90 * PdfPageFormat.mm,
          height: 50 * PdfPageFormat.mm,
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: .5)),
          child: pw.Row(
            children: [
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(
                  errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                ),
                data: protocolCode(protocol, date: date),
                width: 34 * PdfPageFormat.mm,
                height: 34 * PdfPageFormat.mm,
                drawText: false,
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Pomiary elektryczne', style: strong),
                    if (protocol.number.isNotEmpty)
                      pw.Text('Protokół ${protocol.number}', style: small),
                    pw.Text('Data: $date', style: small),
                    if (protocol.nextDate.isNotEmpty) ...[
                      pw.SizedBox(height: 4),
                      pw.Text('Następne badanie:', style: small),
                      pw.Text(protocol.nextDate, style: strong),
                    ],
                    pw.SizedBox(height: 4),
                    for (final line in [company, phone])
                      if (line.isNotEmpty) pw.Text(line, style: small),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return doc.save();
}
