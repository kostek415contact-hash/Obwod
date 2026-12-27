import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../clients/clients.dart';
import 'protocols.dart';

Future<Uint8List> buildProtocolPdf({
  required Protocol protocol,
  required Client? client,
  required String Function(String) setting,
  required ByteData regular,
  required ByteData bold,
}) async {
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ),
  );
  final d = DateTime.fromMillisecondsSinceEpoch(protocol.createdAt);
  final date =
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  final strong = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  var lp = 0;

  List<String> row(Circuit c) {
    final a = protocol.assessCircuit(c);
    final ik = c.zs == null || c.zs == 0 ? null : protocol.u0 / c.zs!;
    return [
      '${++lp}',
      [c.name, c.note].where((s) => s.isNotEmpty).join('\n'),
      tripFactors.containsKey(c.type)
          ? '${c.type}${formatNumber(c.amps)}'
          : 'Ia=${formatNumber(c.ia)} A',
      formatNumber(c.zs),
      formatNumber(a.zsMax, 3),
      formatNumber(ik, 0),
      c.riso == null ? '' : '${formatNumber(c.riso)} (${c.testVoltage} V)',
      formatNumber(minInsulation(c.testVoltage)),
      c.hasRcd ? '${c.rcdMa}${c.selective ? ' S' : ''}' : '-',
      formatNumber(c.rcdTime, 0),
      formatNumber(c.rcdTrip, 1),
      formatNumber(c.pe),
      [a.verdict.label, ...a.problems].join('\n'),
    ];
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      maxPages: 100,
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Strona ${c.pageNumber} z ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ),
      build: (_) => [
        pw.Text(
          [
            setting('company'),
            setting('address'),
            if (setting('nip').isNotEmpty) 'NIP ${setting('nip')}',
            setting('phone'),
          ].where((s) => s.isNotEmpty).join(', '),
          style: const pw.TextStyle(fontSize: 9),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          'Protokół pomiarów elektrycznych z dnia $date',
          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        for (final line in [
          protocol.title,
          if (client != null)
            'Zleceniodawca: ${[client.name, client.address].where((s) => s.isNotEmpty).join(', ')}',
          if (protocol.place.isNotEmpty) 'Obiekt: ${protocol.place}',
          'Układ sieci: ${protocol.network}, Uo = ${formatNumber(protocol.u0, 0)} V',
          if (protocol.meter.isNotEmpty) 'Przyrząd: ${protocol.meter}',
          if (protocol.inspector.isNotEmpty) 'Pomiary: ${protocol.inspector}',
        ])
          if (line.isNotEmpty)
            pw.Text(line, style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: [
            'Lp',
            'Obwód',
            'Zab.',
            'Zs [Ω]',
            'Zs dop. [Ω]',
            'Ik [A]',
            'Riso [MΩ]',
            'Riso min [MΩ]',
            'RCD [mA]',
            't [ms]',
            'IΔ [mA]',
            'PE [Ω]',
            'Ocena',
          ],
          data: [for (final c in protocol.circuits) row(c)],
          headerStyle: pw.TextStyle(
            fontSize: 7,
            fontWeight: pw.FontWeight.bold,
          ),
          cellStyle: const pw.TextStyle(fontSize: 7),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          columnWidths: const {
            0: pw.FlexColumnWidth(.6),
            1: pw.FlexColumnWidth(3),
            12: pw.FlexColumnWidth(2),
          },
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          'Kryteria: Zs ≤ Uo/Ia${protocol.strict ? ' × 2/3' : ''} (Ia: B 5×In, C 10×In, D 20×In)'
          '${protocol.network == 'TT' ? '; z RCD w układzie TT: Zs ≤ 50 V / IΔn' : ''}; '
          'Riso ≥ 0,5 MΩ przy 250 V, ≥ 1 MΩ przy 500 i 1000 V; '
          'RCD: t ≤ 300 ms (S: 130-500 ms), IΔ od 0,5 do 1 IΔn. Ciągłość PE zapisana bez oceny.',
          style: const pw.TextStyle(fontSize: 8),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Ocena końcowa: ${protocol.verdict.label}', style: strong),
        if (protocol.notes.isNotEmpty) pw.Text('Uwagi: ${protocol.notes}'),
        pw.SizedBox(height: 36),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Wykonał: ..............................'),
            pw.Text('Odebrał: ..............................'),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}
