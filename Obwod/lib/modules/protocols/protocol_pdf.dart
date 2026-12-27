import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../clients/clients.dart';
import 'protocols.dart';

String _short(Verdict v) => switch (v) {
  Verdict.ok => 'dobra',
  Verdict.fail => 'ZŁA',
  Verdict.incomplete => 'brak danych',
};

String _result(Verdict v) => switch (v) {
  Verdict.ok => 'pozytywny',
  Verdict.fail => 'NEGATYWNY',
  Verdict.incomplete => 'nieustalony (niepełne dane)',
};

/// Układ jak w programach do protokołów: strona tytułowa, potem osobna
/// tabela na każde badanie z legendą, kryterium i normą.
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
  const small = pw.TextStyle(fontSize: 8);
  final number = protocol.number.isEmpty ? '' : ' nr ${protocol.number}';
  final all = [
    for (var i = 0; i < protocol.circuits.length; i++)
      (
        lp: '${i + 1}',
        c: protocol.circuits[i],
        a: protocol.assessCircuit(protocol.circuits[i]),
      ),
  ];
  final rooms = {for (final r in all) r.c.room};
  final rcds = all.where((r) => r.c.hasRcd).toList();
  final continuity = all.where((r) => r.c.pe != null).toList();

  final tests = <(String, Verdict?)>[
    (
      'Ochrona przez samoczynne wyłączenie zasilania (pętla zwarcia)',
      combine(all.map((r) => r.a.loop)),
    ),
    if (rcds.isNotEmpty)
      ('Wyłączniki różnicowoprądowe', combine(rcds.map((r) => r.a.rcd!))),
    ('Rezystancja izolacji', combine(all.map((r) => r.a.insulation))),
    if (continuity.isNotEmpty) ('Ciągłość przewodów ochronnych', null),
  ];

  pw.Widget grid(
    List<String> headers,
    List<List<String>> data, {
    Map<int, pw.TableColumnWidth>? widths,
  }) => pw.TableHelper.fromTextArray(
    headers: headers,
    data: data,
    columnWidths: widths,
    headerStyle: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
    cellStyle: const pw.TextStyle(fontSize: 7),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
    headerAlignment: pw.Alignment.center,
    cellAlignment: pw.Alignment.center,
    cellAlignments: {2: pw.Alignment.centerLeft},
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 3),
    border: pw.TableBorder.all(width: .5),
  );

  pw.Widget info(List<(String, String)> rows) => pw.Table(
    border: pw.TableBorder.all(width: .5),
    columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(2.6)},
    children: [
      for (final (label, value) in rows)
        if (value.isNotEmpty)
          pw.TableRow(
            children: [
              pw.Container(
                color: PdfColors.grey200,
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(label, style: small),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(value, style: const pw.TextStyle(fontSize: 9)),
              ),
            ],
          ),
    ],
  );

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
    ),
  );

  pw.Widget note(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 4),
    child: pw.Text(text, style: small),
  );

  /// Tabela badania, z podziałem na pomieszczenia.
  Iterable<pw.Widget> byRoom<T extends ({String lp, Circuit c, Assessment a})>(
    List<T> rows,
    pw.Widget Function(List<T>) table,
  ) sync* {
    for (final room in rooms) {
      final part = rows.where((r) => r.c.room == room).toList();
      if (part.isEmpty) continue;
      if (room.isNotEmpty) {
        yield pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6, bottom: 2),
          child: pw.Text(
            room,
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
          ),
        );
      }
      yield table(part);
    }
  }

  const nameWidths = {
    0: pw.FixedColumnWidth(20),
    1: pw.FixedColumnWidth(34),
    2: pw.FlexColumnWidth(3),
  };

  var section = 0;
  List<pw.Widget> loop() => [
    heading(
      '${++section}. Badanie ochrony przed porażeniem przez samoczynne wyłączenie zasilania',
    ),
    note(
      'Układ sieci ${protocol.network}, Uo = ${formatNumber(protocol.u0, 0)} V, UL = 50 V. '
      'Podstawa: PN-HD 60364-4-41, PN-HD 60364-6.',
    ),
    ...byRoom(
      all,
      (rows) => grid(
        [
          'Lp',
          'Symbol',
          'Badany punkt',
          'Zabezp.',
          'In [A]',
          'Ia [A]',
          'Zs [Ω]',
          'Za [Ω]',
          'Ik [A]',
          'Ocena',
        ],
        [
          for (final r in rows)
            [
              r.lp,
              r.c.symbol,
              [r.c.name, r.c.note].where((s) => s.isNotEmpty).join('\n'),
              r.c.type,
              formatNumber(r.c.amps),
              formatNumber(r.c.tripCurrent),
              formatNumber(r.c.zs),
              formatNumber(r.a.zsMax, 3),
              r.c.zs == null || r.c.zs == 0
                  ? ''
                  : formatNumber(protocol.u0 / r.c.zs!, 0),
              _short(r.a.loop),
            ],
        ],
        widths: nameWidths,
      ),
    ),
    note(
      'In: prąd znamionowy zabezpieczenia; Ia: prąd zapewniający samoczynne wyłączenie '
      '(B 5×In, C 10×In, D 20×In); Zs: zmierzona impedancja pętli zwarcia; '
      'Za: dopuszczalna = Uo/Ia${protocol.strict ? ' × 2/3' : ''}'
      '${protocol.network == 'TT' ? ' (z RCD w układzie TT: 50 V / IΔn)' : ''}; Ik = Uo/Zs. '
      'Ocena dobra, gdy Zs ≤ Za.',
    ),
  ];

  List<pw.Widget> rcd() => [
    heading('${++section}. Badanie wyłączników różnicowoprądowych'),
    note(
      'Podstawa: PN-HD 60364-6, PN-HD 60364-4-41, PN-EN 61008-1, PN-EN 61009-1.',
    ),
    ...byRoom(
      rcds,
      (rows) => grid(
        [
          'Lp',
          'Symbol',
          'Badany punkt',
          'Typ',
          'TEST',
          'IΔn [mA]',
          'Ia [mA]',
          'ta [ms]',
          't RCD [ms]',
          'UB [V]',
          'Ocena',
        ],
        [
          for (final r in rows)
            [
              r.lp,
              r.c.symbol,
              r.c.name,
              '${r.c.rcdType}${r.c.selective ? ' S' : ''}',
              r.c.rcdButton ? 'tak' : 'NIE',
              '${r.c.rcdMa}',
              formatNumber(r.c.rcdTrip, 1),
              r.c.selective ? '130-500' : '300',
              formatNumber(r.c.rcdTime, 0),
              formatNumber(r.c.touch, 1),
              _short(r.a.rcd!),
            ],
        ],
        widths: nameWidths,
      ),
    ),
    note(
      'IΔn: znamionowy prąd różnicowy; Ia: zmierzony prąd zadziałania; ta: czas dopuszczalny; '
      't RCD: czas zmierzony przy IΔn; UB: napięcie dotykowe. Ocena dobra, gdy działa przycisk TEST, '
      't RCD mieści się w ta, 0,5 IΔn ≤ Ia ≤ IΔn (jeśli mierzony) i UB ≤ 50 V (jeśli mierzone).',
    ),
  ];

  List<pw.Widget> isolation() {
    final out = <pw.Widget>[
      heading('${++section}. Badanie rezystancji izolacji'),
      note('Podstawa: PN-HD 60364-6, tablica 6.1. Wyniki w MΩ.'),
    ];
    for (final phases in [1, 3]) {
      final group = all.where((r) => r.c.phases == phases).toList();
      if (group.isEmpty) continue;
      final pairs = isolationPairs(phases, protocol.network);
      // pojedyncza wartość z protokołów sprzed wersji 0.6
      final single = group.any((r) => r.c.iso.isEmpty && r.c.riso != null);
      out.add(note(phases == 1 ? 'Obwody 1-fazowe' : 'Obwody 3-fazowe'));
      out.addAll(
        byRoom(
          group,
          (rows) => grid(
            [
              'Lp',
              'Symbol',
              'Nazwa obwodu',
              'U [V]',
              ...pairs,
              if (single) 'Riso',
              'Ra',
              'Ocena',
            ],
            [
              for (final r in rows)
                [
                  r.lp,
                  r.c.symbol,
                  r.c.name,
                  '${r.c.testVoltage}',
                  for (final p in pairs) r.c.iso[p] ?? '',
                  if (single) r.c.iso.isEmpty ? formatNumber(r.c.riso) : '',
                  formatNumber(minInsulation(r.c.testVoltage)),
                  _short(r.a.insulation),
                ],
            ],
            widths: nameWidths,
          ),
        ),
      );
    }
    out.add(
      note(
        'U: napięcie probiercze; Ra: najmniejsza dopuszczalna rezystancja '
        '(0,5 MΩ przy 250 V, 1 MΩ przy 500 i 1000 V). Ocena dobra, gdy każdy wynik ≥ Ra.',
      ),
    );
    return out;
  }

  List<pw.Widget> pe() => [
    heading('${++section}. Ciągłość przewodów ochronnych'),
    note('Podstawa: PN-HD 60364-6.'),
    ...byRoom(
      continuity,
      (rows) => grid(
        ['Lp', 'Symbol', 'Badany punkt', 'R [Ω]'],
        [
          for (final r in rows)
            [r.lp, r.c.symbol, r.c.name, formatNumber(r.c.pe)],
        ],
        widths: nameWidths,
      ),
    ),
  ];

  pw.Widget signature(String role, String name) => pw.Expanded(
    child: pw.Column(
      children: [
        pw.Text(role, style: small),
        pw.Text(name.isEmpty ? ' ' : name, style: small),
        pw.SizedBox(height: 32),
        pw.Text('..........................................', style: small),
      ],
    ),
  );

  final company = [
    setting('company'),
    setting('address'),
    if (setting('nip').isNotEmpty) 'NIP ${setting('nip')}',
    setting('phone'),
    setting('email'),
  ].where((s) => s.isNotEmpty).join(', ');

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      maxPages: 200,
      header: (_) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 8),
        padding: const pw.EdgeInsets.only(bottom: 3),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(width: .5)),
        ),
        child: pw.Row(
          children: [
            pw.Expanded(child: pw.Text(setting('company'), style: small)),
            pw.Text('Protokół$number z dnia $date', style: small),
          ],
        ),
      ),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Strona ${c.pageNumber} z ${c.pagesCount}',
          style: small,
        ),
      ),
      build: (_) => [
        pw.Center(
          child: pw.Text(
            'PROTOKÓŁ$number',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.Center(
          child: pw.Text(
            'z badań i pomiarów instalacji elektrycznej (badanie ${protocol.testKind})',
            style: const pw.TextStyle(fontSize: 11),
          ),
        ),
        pw.SizedBox(height: 14),
        info([
          (
            'Zleceniodawca',
            [
              client?.name ?? '',
              client?.address ?? '',
              client?.phone ?? '',
            ].where((s) => s.isNotEmpty).join(', '),
          ),
          (
            'Obiekt',
            [
              protocol.title,
              protocol.place,
            ].where((s) => s.isNotEmpty).join(', '),
          ),
          ('Wykonawca', company),
          ('Data pomiarów', date),
          ('Następne badanie', protocol.nextDate),
          (
            'Zasilanie',
            'układ ${protocol.network}, Uo = ${formatNumber(protocol.u0, 0)} V, UL = 50 V',
          ),
          ('Warunki pomiarów', protocol.conditions),
          ('Przyrząd', protocol.meter),
          ('Pomiary wykonał', protocol.inspector),
        ]),
        heading('Zestawienie badań'),
        grid(
          ['Lp', 'Punkt', 'Badanie', 'Wynik'],
          [
            for (var i = 0; i < tests.length; i++)
              [
                '${i + 1}',
                'pkt ${i + 1}',
                tests[i].$1,
                tests[i].$2 == null ? 'zapisane wyniki' : _result(tests[i].$2!),
              ],
          ],
          widths: const {
            0: pw.FixedColumnWidth(20),
            1: pw.FixedColumnWidth(34),
            2: pw.FlexColumnWidth(3),
          },
        ),
        if (protocol.norms.isNotEmpty) ...[
          heading('Normy i przepisy'),
          for (final line in protocol.norms.split('\n'))
            if (line.trim().isNotEmpty)
              pw.Text('- ${line.trim()}', style: small),
          if (protocol.testKind == 'okresowe')
            pw.Text('- Ustawa Prawo budowlane, art. 62 ust. 1', style: small),
        ],
        if (protocol.notes.isNotEmpty) ...[
          heading('Uwagi i zalecenia'),
          pw.Text(protocol.notes, style: const pw.TextStyle(fontSize: 9)),
        ],
        heading('Orzeczenie'),
        pw.Text(switch (protocol.verdict) {
          Verdict.ok => 'Wyniki pomiarów są pozytywne. Instalacja w zbadanym zakresie nadaje się do eksploatacji.',
          Verdict.fail => 'Wyniki pomiarów są NEGATYWNE. Instalacja nie nadaje się do eksploatacji do czasu usunięcia usterek.',
          Verdict.incomplete => 'Brak orzeczenia: dane pomiarowe są niepełne.',
        }, style: strong),
        pw.SizedBox(height: 24),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            signature('Pomiary wykonał', protocol.inspector),
            signature('Sprawdził', protocol.supervisor),
            signature('Odebrał', ''),
          ],
        ),
        if (all.isNotEmpty) ...[
          pw.NewPage(),
          ...loop(),
          if (rcds.isNotEmpty) ...rcd(),
          ...isolation(),
          if (continuity.isNotEmpty) ...pe(),
        ],
      ],
    ),
  );
  return doc.save();
}
