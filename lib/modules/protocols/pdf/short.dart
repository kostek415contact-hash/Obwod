import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/core/util/legal.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

import 'package:obwod/modules/protocols/pdf/context.dart';
import 'package:obwod/modules/protocols/pdf/frame.dart';
import 'package:obwod/modules/protocols/pdf/reference.dart';
import 'package:obwod/modules/protocols/pdf/summary.dart';
import 'package:obwod/modules/protocols/pdf/surveys.dart';

/// Skrócony protokół: dane i orzeczenie, wyniki, oględziny i podpisy, zdjęcia
/// i załączniki. Te same wyniki co w pełnym, bez legendy, statystyk i spisu.
void addShortPages(PdfContext x, void Function() onPage) {
  final p = x.protocol;
  x.doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      maxPages: 300,
      header: (_) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 10),
        padding: const pw.EdgeInsets.only(bottom: 4),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(width: 2.5, color: PdfColors.amber),
          ),
        ),
        child: pw.Row(
          children: [
            pw.Expanded(child: pw.Text(x.company, style: strong)),
            pw.Text('Protokół ${p.number}', style: normal),
          ],
        ),
      ),
      footer: (c) {
        onPage();
        return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'Wyniki dotyczą stanu instalacji w dniu badania.',
                  style: small,
                ),
              ),
              pw.Text('Strona ${c.pageNumber} z ${c.pagesCount}', style: small),
            ],
          ),
        );
      },
      build: (_) => [
        ..._title(x),
        if (x.all.isNotEmpty) ...[pw.NewPage(), ..._results(x)],
        // bez oględzin podpisy idą zaraz pod wynikami
        if (surveysOf(p).isNotEmpty) ...[pw.NewPage(), ...surveysSection(x)],
        ..._closing(x),
        pw.SizedBox(height: 10),
        pw.Align(alignment: pw.Alignment.centerRight, child: protocolQr(x)),
        if (x.pictures.isNotEmpty) ...[pw.NewPage(), ...picturesSection(x)],
        if (x.attachments.isNotEmpty) ...[pw.NewPage(), ...attachedSection(x)],
      ],
    ),
  );
}

List<pw.Widget> _title(PdfContext x) {
  final p = x.protocol;
  final client = x.client;
  final rows = [
    ('Obiekt', x.place.replaceAll('\n', ', ')),
    (
      'Zlecający',
      [
        client?.name ?? '',
        client?.phone ?? '',
      ].where((s) => s.isNotEmpty).join(', '),
    ),
    ('Wykonawca', [x.company, ...x.contact].join(', ')),
    ('Rodzaj badania', p.testKind),
    ('Instalacja', p.installation),
    ('Data badania', x.date),
    ('Następne badanie', x.next),
    ('Pogoda', p.conditions),
    ('Układ sieci', p.usedNetworks.join(', ')),
    (
      'Miernik',
      [
        p.meter,
        if (p.text('meterSerial').isNotEmpty) 'nr ${p.text('meterSerial')}',
        if (p.text('meterCalibration').isNotEmpty)
          'wzorcowanie do ${p.text('meterCalibration')}',
      ].where((s) => s.isNotEmpty).join(', '),
    ),
  ];
  final found = faults(p);
  return [
    pw.SizedBox(height: 16),
    pw.Text(
      'Protokół z pomiarów ochronnych',
      style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
    ),
    pw.SizedBox(height: 14),
    pw.TableHelper.fromTextArray(
      headerCount: 0,
      data: [
        for (final (name, value) in rows) [name, value.isEmpty ? '-' : value],
      ],
      columnWidths: const {
        0: pw.FixedColumnWidth(110),
        1: pw.FlexColumnWidth(),
      },
      cellStyle: const pw.TextStyle(fontSize: 9),
      cellAlignment: pw.Alignment.centerLeft,
      border: pw.TableBorder.all(width: .5),
    ),
    pw.SizedBox(height: 16),
    x.box(
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Orzeczenie:', style: strong),
          pw.SizedBox(height: 6),
          pw.Text(switch (p.verdict) {
            Verdict.ok => 'Instalacja nadaje się do eksploatacji',
            Verdict.fail => 'Instalacja NIE nadaje się do eksploatacji do czasu usunięcia usterek',
            Verdict.incomplete => 'Brak orzeczenia: dane pomiarowe są niepełne',
          }, style: normal),
          if (p.text('verdictNote').isNotEmpty)
            pw.Text(p.text('verdictNote'), style: normal),
        ],
      ),
    ),
    if (found.isNotEmpty) ...[
      x.bar('Stwierdzone usterki'),
      for (final f in found) pw.Text(f, style: normal),
      pw.SizedBox(height: 8),
    ],
    ...actsSection(x),
  ];
}

List<pw.Widget> _results(PdfContext x) {
  final p = x.protocol;
  String n(double? v) => formatNumber(v, 3);
  return [
    x.bar('Pętla zwarcia, RCD i ciągłość', size: 12),
    pw.Text(
      'U0 = ${formatNumber(p.u0, 0)} V${p.strict ? ', poprawka 2/3' : ''}',
      style: small,
    ),
    ...x.byRoom(
      x.all,
      (rows) => x.grid(
        [
          'Lp.',
          'Badany punkt',
          'Układ',
          'Zab.',
          'Zs [Ω]',
          'Zs dop. [Ω]',
          't [ms]',
          'IΔ [mA]',
          'R PE [Ω]',
          'Ocena',
        ],
        [
          for (final r in rows)
            [
              r.lp,
              [
                if (r.c.testsRcd) 'RCD${x.rcdNo[r.c.id]}',
                [x.named(r.c), r.c.note].where((s) => s.isNotEmpty).join('\n'),
              ].where((s) => s.isNotEmpty).join(' '),
              p.networkOf(r.c),
              rcdOnly(r.c)
                  ? ''
                  : protectionLabel(r.c.type, formatNumber(r.c.amps ?? r.c.ia)),
              n(r.c.zs),
              n(r.a.zsMax),
              r.c.testsRcd
                  ? r.c.rcdTimeText
                  : r.c.hasRcd
                  ? switch (rcdMark(p.circuits, r.c)) {
                      '' => 'wspólny',
                      final mark => 'za $mark',
                    }
                  : '',
              r.c.testsRcd ? n(r.c.rcdTrip) : '',
              n(r.c.pe),
              rating(r.a.verdict),
            ],
        ],
        widths: const {0: pw.FixedColumnWidth(18), 1: pw.FlexColumnWidth(3)},
        left: 1,
      ),
    ),
    if (x.insulated.isNotEmpty) ...[
      pw.SizedBox(height: 12),
      pw.NewPage(freeSpace: 80),
      x.bar('Rezystancja izolacji', size: 12),
      x.grid(
        ['Lp.', 'Obwód', 'U próby [V]', 'Wyniki [MΩ]', 'Min. [MΩ]', 'Ocena'],
        [
          for (final r in x.insulated)
            [
              r.lp,
              [r.c.symbol, r.c.name].where((s) => s.isNotEmpty).join(' '),
              '${r.c.testVoltage}',
              r.c.iso.isEmpty
                  ? n(r.c.riso)
                  : r.c.iso.entries
                        .map((e) => '${e.key}: ${e.value}')
                        .join(', '),
              n(minInsulation(r.c)),
              switch (r.a.insulation) {
                final v? => rating(v),
                null => '',
              },
            ],
        ],
        widths: const {
          0: pw.FixedColumnWidth(18),
          1: pw.FlexColumnWidth(2),
          3: pw.FlexColumnWidth(3),
        },
        left: 1,
      ),
    ],
  ];
}

/// Uwagi i podpisy.
List<pw.Widget> _closing(PdfContext x) {
  final p = x.protocol;
  pw.Widget person(String role, String key, String name) => pw.Expanded(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          height: 60,
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(width: .7)),
          ),
        ),
        pw.Text(role, style: strong),
        pw.Text(name, style: normal),
        pw.Text(
          [
            p.text('${key}Cert'),
            if (p.text('${key}Valid').isNotEmpty)
              'ważne do ${p.text('${key}Valid')}',
          ].where((s) => s.isNotEmpty).join(', '),
          style: small,
        ),
      ],
    ),
  );
  return [
    for (final (title, value) in [
      ('Uwagi do orzeczenia', p.notes),
      ('Ograniczenia przy pomiarach', p.text('limitations')),
      ('Niezgodności z aktualnie obowiązującymi normami', p.text('deviations')),
    ])
      if (value.isNotEmpty) ...[
        pw.SizedBox(height: 8),
        x.bar(title),
        pw.Text(value, style: normal),
      ],
    pw.NewPage(freeSpace: 130),
    pw.SizedBox(height: 16),
    pw.Row(
      children: [
        person('Pomiary wykonał', 'inspector', p.inspector),
        pw.SizedBox(width: 30),
        person('Sprawdził', 'supervisor', p.supervisor),
      ],
    ),
    if (p.approvalLine.isNotEmpty) ...[
      pw.SizedBox(height: 8),
      pw.Text(p.approvalLine, style: strong),
    ],
    if (p.signed case final sign?) ...[
      pw.SizedBox(height: 14),
      pw.Text('Odbiorca: ${sign.name}, ${sign.date}', style: normal),
      pw.SizedBox(height: 50, width: 160, child: pw.SvgImage(svg: sign.svg)),
      pw.Text(signatureScope, style: small),
      pw.Text(
        privacyNotice(
          [
            x.company,
            x.setting('address'),
          ].where((s) => s.isNotEmpty).join(', '),
        ),
        style: small,
      ),
    ],
  ];
}
