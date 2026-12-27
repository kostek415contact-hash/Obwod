import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/legal.dart';
import '../../core/version.dart';
import '../clients/clients.dart';
import 'protocols.dart';

String _rating(Verdict v) => switch (v) {
  Verdict.ok => 'Pozytywna',
  Verdict.fail => 'NEGATYWNA',
  Verdict.incomplete => 'Brak danych',
};

typedef _Row = ({String lp, Circuit c, Assessment a});

/// Tablica 41.1 (PN-HD 60364-4-41): najdłuższe czasy wyłączenia w sekundach.
const _times = [
  ['System', '50-120 V', '120-230 V', '230-400 V', 'ponad 400 V'],
  ['', 'a.c. / d.c.', 'a.c. / d.c.', 'a.c. / d.c.', 'a.c. / d.c.'],
  ['TN / IT', '0,8 / *', '0,4 / 1', '0,2 / 0,4', '0,1 / 0,1'],
  ['TT', '0,3 / *', '0,2 / 0,4', '0,07 / 0,2', '0,04 / 0,1'],
];

/// Układ znany z programów do protokołów z pomiarów: strona tytułowa,
/// orzeczenie, wyniki, legenda, kryteria, akty prawne, załączniki, informacje,
/// statystyki, terminy i spis treści.
Future<Uint8List> buildProtocolPdf({
  required Protocol protocol,
  required Client? client,
  required String Function(String) setting,
  required ByteData regular,
  required ByteData bold,
  Uint8List? logo,
  List<(String, Uint8List)> attachments = const [],
}) async {
  final font = pw.Font.ttf(regular), heavy = pw.Font.ttf(bold);
  // spis treści potrzebuje numerów stron: pierwszy przebieg je zbiera
  final pages = <String, int>{};
  Future<Uint8List> render() => _render(
    protocol: protocol,
    client: client,
    setting: setting,
    theme: pw.ThemeData.withFont(base: font, bold: heavy),
    logo: logo,
    attachments: attachments,
    pages: pages,
  );
  await render();
  return render();
}

Future<Uint8List> _render({
  required Protocol protocol,
  required Client? client,
  required String Function(String) setting,
  required pw.ThemeData theme,
  required Uint8List? logo,
  required List<(String, Uint8List)> attachments,
  required Map<String, int> pages,
}) {
  final doc = pw.Document(theme: theme);
  final d = DateTime.fromMillisecondsSinceEpoch(protocol.createdAt);
  final date =
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  final number = protocol.number.isEmpty ? '' : 'Prot ${protocol.number}';
  final image = logo == null ? null : pw.MemoryImage(logo);
  final next = protocol.nextDate.isEmpty ? '-' : protocol.nextDate;
  final place = [
    protocol.title,
    protocol.place.isEmpty ? client?.address ?? '' : protocol.place,
  ].where((s) => s.isNotEmpty).join('\n');
  const small = pw.TextStyle(fontSize: 8);
  const normal = pw.TextStyle(fontSize: 10);
  final strong = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  final company = setting('company').isEmpty
      ? protocol.inspector
      : setting('company');
  final contact = [
    setting('address'),
    if (setting('phone').isNotEmpty) 'tel. ${setting('phone')}',
    if (setting('email').isNotEmpty) 'e-mail: ${setting('email')}',
    if (setting('nip').isNotEmpty) 'NIP ${setting('nip')}',
  ].where((s) => s.isNotEmpty).toList();
  final people = [
    if (protocol.inspector.isNotEmpty) protocol.inspector,
    if (protocol.supervisor.isNotEmpty) protocol.supervisor,
  ].join('; ');

  final all = <_Row>[
    for (var i = 0; i < protocol.circuits.length; i++)
      (
        lp: '${i + 1}',
        c: protocol.circuits[i],
        a: protocol.assessCircuit(protocol.circuits[i]),
      ),
  ];
  final rcds = all.where((r) => r.c.hasRcd).toList();
  final continuity = all.where((r) => r.c.pe != null).toList();
  final rooms = {for (final r in all) r.c.room};
  final net = protocol.network;
  final loopTitle =
      '($net) Badanie ochrony przed porażeniem przez samoczynne wyłączenie';
  const rcdTitle = 'Badanie wyłączników różnicowoprądowych';
  const isoTitle = 'Badanie rezystancji izolacji';
  const peTitle = 'Badanie ciągłości przewodów ochronnych';
  final titles = [
    loopTitle,
    if (rcds.isNotEmpty) rcdTitle,
    isoTitle,
    if (continuity.isNotEmpty) peTitle,
  ];

  /// Zapamiętuje stronę, na której zaczyna się rozdział.
  pw.Widget mark(String name) => pw.Builder(
    builder: (context) {
      pages[name] = context.pageNumber;
      return pw.SizedBox();
    },
  );

  pw.Widget bar(String text, {double size = 11}) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: 4),
    padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
    decoration: pw.BoxDecoration(border: pw.Border.all(width: 1)),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold),
    ),
  );

  /// Ramka z cieniem jak na stronie z orzeczeniem.
  pw.Widget box(pw.Widget child) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: 16),
    decoration: const pw.BoxDecoration(color: PdfColors.grey500),
    padding: const pw.EdgeInsets.only(right: 3, bottom: 3),
    child: pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(width: 1),
      ),
      child: child,
    ),
  );

  pw.Widget labelled(String label, String value) => pw.RichText(
    text: pw.TextSpan(
      style: normal,
      children: [
        pw.TextSpan(text: '$label: ', style: strong),
        pw.TextSpan(text: value),
      ],
    ),
  );

  pw.Widget check(String label, bool on) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Container(
        width: 8,
        height: 8,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(border: pw.Border.all(width: .7)),
        child: on
            ? pw.Container(width: 4.5, height: 4.5, color: PdfColors.black)
            : null,
      ),
      pw.SizedBox(width: 4),
      pw.Text(label, style: small),
    ],
  );

  pw.Widget grid(
    List<String>? headers,
    List<List<String>> data, {
    Map<int, pw.TableColumnWidth>? widths,
    double size = 7.5,
    int? left = 2,
  }) => pw.TableHelper.fromTextArray(
    headers: headers,
    headerCount: headers == null ? 0 : 1,
    data: data,
    columnWidths: widths,
    headerStyle: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold),
    cellStyle: pw.TextStyle(fontSize: size),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey400),
    headerAlignment: pw.Alignment.center,
    cellAlignment: pw.Alignment.center,
    cellAlignments: left == null ? null : {left: pw.Alignment.centerLeft},
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
    border: pw.TableBorder.all(width: .5),
  );

  const nameWidths = {
    0: pw.FixedColumnWidth(18),
    1: pw.FixedColumnWidth(36),
    2: pw.FlexColumnWidth(3),
  };

  Iterable<pw.Widget> byRoom(
    List<_Row> rows,
    pw.Widget Function(List<_Row>) table,
  ) sync* {
    for (final room in rooms) {
      final part = rows.where((r) => r.c.room == room).toList();
      if (part.isEmpty) continue;
      // nazwa pomieszczenia nie może zostać sama na dole strony
      yield pw.NewPage(freeSpace: 70);
      yield pw.SizedBox(height: 4);
      yield bar(room.isEmpty ? 'Obiekt' : room, size: 9);
      yield table(part);
    }
  }

  // ---- wyniki ----
  List<pw.Widget> results() => [
    mark('wyniki'),
    bar('Wyniki pomiarowe', size: 13),
    mark(loopTitle),
    bar(loopTitle, size: 9),
    pw.Text(
      'Un = ${formatNumber(protocol.u0, 0)} V, UL = 50 V, ta = ${net == 'TT' ? 200 : 400} ms'
      '${protocol.strict ? ', poprawka 2/3' : ''}',
      style: small,
    ),
    ...byRoom(
      all,
      (rows) => grid(
        [
          'Lp.',
          'Symbol',
          'Badany punkt',
          'Wyłącznik',
          'Typ',
          'In [A]',
          'Ia [A]',
          net == 'TT' ? 'Rs [Ω]' : 'Zs [Ω]',
          net == 'TT' ? 'Ra [Ω]' : 'Za [Ω]',
          'Ocena',
        ],
        [
          for (final r in rows)
            [
              r.lp,
              r.c.symbol,
              [r.c.name, r.c.note].where((s) => s.isNotEmpty).join('\n'),
              r.c.breaker,
              r.c.type,
              formatNumber(r.c.amps),
              formatNumber(r.c.tripCurrent),
              formatNumber(r.c.zs),
              formatNumber(r.a.zsMax),
              _rating(r.a.loop),
            ],
        ],
        widths: nameWidths,
      ),
    ),
    if (rcds.isNotEmpty) ...[
      pw.NewPage(freeSpace: 100),
      pw.SizedBox(height: 12),
      mark(rcdTitle),
      bar(rcdTitle, size: 9),
      ...byRoom(
        rcds,
        (rows) => grid(
          [
            'Lp.',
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
                _rating(r.a.rcd!),
              ],
          ],
          widths: nameWidths,
        ),
      ),
    ],
    pw.NewPage(freeSpace: 100),
    pw.SizedBox(height: 12),
    mark(isoTitle),
    bar(isoTitle, size: 9),
    // obwody z PEN mają inne pary żył, więc osobną tabelę
    for (final (phases, pen) in [(1, false), (1, true), (3, false), (3, true)])
      if (all.any((r) => r.c.phases == phases && r.c.pen == pen))
        ...() {
          final group = all
              .where((r) => r.c.phases == phases && r.c.pen == pen)
              .toList();
          final pairs = isolationPairs(phases, net, pen: pen);
          // pojedyncza wartość z protokołów sprzed wersji 0.6
          final single = group.any((r) => r.c.iso.isEmpty && r.c.riso != null);
          return byRoom(
            group,
            (rows) => grid(
              [
                'Lp.',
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
                    _rating(r.a.insulation),
                  ],
              ],
              widths: nameWidths,
              size: phases == 3 ? 6.5 : 7.5,
            ),
          );
        }(),
    if (continuity.isNotEmpty) ...[
      pw.NewPage(freeSpace: 100),
      pw.SizedBox(height: 12),
      mark(peTitle),
      bar(peTitle, size: 9),
      ...byRoom(
        continuity,
        (rows) => grid(
          ['Lp.', 'Symbol', 'Badany punkt', 'R [Ω]'],
          [
            for (final r in rows)
              [r.lp, r.c.symbol, r.c.name, formatNumber(r.c.pe)],
          ],
          widths: nameWidths,
        ),
      ),
    ],
  ];

  // ---- legenda ----
  List<pw.Widget> legend() {
    List<pw.Widget> part(String title, List<String> lines) => [
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
        child: pw.Text(
          title,
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
      ),
      for (final line in lines) pw.Text(line, style: normal),
    ];
    return [
      mark('legenda'),
      bar('Legenda', size: 12),
      ...part(loopTitle, [
        'Wyłącznik: nazwa elementu zabezpieczającego obwód',
        'Typ: charakterystyka zabezpieczenia',
        'In [A]: prąd znamionowy zabezpieczenia',
        'Ia [A]: prąd powodujący wyzwolenie zabezpieczenia (B 5×In, C 10×In, D 20×In)',
        net == 'TT'
            ? 'Rs [Ω]: zmierzona rezystancja pętli zwarcia; Ra [Ω]: wartość wymagana'
            : 'Zs [Ω]: zmierzona impedancja pętli zwarcia; Za [Ω]: wartość dopuszczalna',
        'Ocena pozytywna, gdy wartość zmierzona nie przekracza dopuszczalnej',
      ]),
      if (rcds.isNotEmpty)
        ...part(rcdTitle, [
          'IΔn: znamionowy prąd różnicowy; Ia: zmierzony prąd zadziałania',
          'ta: czas dopuszczalny; t RCD: czas zmierzony przy IΔn; UB: napięcie dotykowe',
          'Ocena pozytywna, gdy działa przycisk TEST, t RCD mieści się w ta,',
          '0,5 IΔn ≤ Ia ≤ IΔn (jeśli mierzony) i UB ≤ 50 V (jeśli mierzone)',
        ]),
      ...part(isoTitle, [
        'U: napięcie probiercze; wyniki w MΩ',
        'Ra: najmniejsza dopuszczalna rezystancja izolacji',
        'Ocena pozytywna, gdy każdy wynik jest nie mniejszy niż Ra',
      ]),
      if (continuity.isNotEmpty)
        ...part(peTitle, ['R [Ω]: zmierzona rezystancja przewodu ochronnego']),
    ];
  }

  // ---- warunki i kryteria ----
  List<pw.Widget> criteria() {
    pw.Widget text(String s) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Text(s, style: normal),
    );
    pw.Widget formula(String s) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      child: pw.Center(child: pw.Text(s, style: strong)),
    );
    return [
      mark('warunki'),
      pw.Center(
        child: pw.Text(
          'Warunki przeprowadzenia prób i pomiarów oraz kryteria oceny',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
      ),
      pw.SizedBox(height: 14),
      text(
        'Ocenę stanu bezpieczeństwa przeprowadzono na podstawie przepisów i norm '
        'wymienionych w rozdziale „Akty prawne i dokumenty normalizacyjne”. '
        'Próby i pomiary wykonano w warunkach zbliżonych do normalnej pracy instalacji.',
      ),
      pw.Text('Pomiar impedancji pętli zwarcia', style: strong),
      pw.SizedBox(height: 4),
      if (net == 'TT') ...[
        text('Układ TT z wyłącznikiem RCD (PN-HD 60364-4-41, pkt 411.5.3):'),
        formula('RA × IΔn ≤ 50 V'),
        text('Układ TT z zabezpieczeniem nadprądowym (pkt 411.5.4):'),
        formula('Zs × Ia ≤ U0'),
      ] else ...[
        text('Układ $net (PN-HD 60364-4-41, pkt 411.4.4):'),
        formula('Zs × Ia ≤ U0'),
      ],
      if (protocol.strict)
        text(
          'Uwzględniono nagrzewanie przewodów: Zs zmierzona ≤ 2/3 × U0 / Ia.',
        ),
      pw.Text(
        'Zs: impedancja pętli zwarcia [Ω]; Ia: prąd samoczynnego zadziałania w wymaganym '
        'czasie [A]; U0: napięcie przewodu fazowego względem ziemi [V]; RA: rezystancja '
        'uziemienia i przewodu ochronnego [Ω]; IΔn: znamionowy prąd różnicowy [A].',
        style: small,
      ),
      pw.SizedBox(height: 14),
      pw.Text(
        'Rezystancja izolacji (PN-HD 60364-6, tablica 6.1)',
        style: strong,
      ),
      pw.SizedBox(height: 4),
      grid(
        ['Obwód', 'Napięcie probiercze [V]', 'Minimum [MΩ]'],
        [
          ['SELV i PELV', '250', '0,5'],
          ['do 500 V włącznie, w tym FELV', '500', '1,0'],
          ['powyżej 500 V', '1000', '1,0'],
        ],
        left: 0,
        size: 8,
      ),
      pw.SizedBox(height: 14),
      pw.Text(
        'Maksymalne czasy wyłączenia [s] (PN-HD 60364-4-41, tablica 41.1)',
        style: strong,
      ),
      pw.SizedBox(height: 4),
      grid(null, _times, left: null, size: 8),
      pw.Text(
        '* wyłączenie może być wymagane z innych powodów niż ochrona przed porażeniem',
        style: small,
      ),
    ];
  }

  List<pw.Widget> acts() {
    final lines = [
      for (final l in protocol.norms.split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    return [
      mark('akty'),
      bar('Akty prawne i dokumenty normalizacyjne', size: 12),
      if (lines.isNotEmpty)
        grid(
          null,
          [
            for (var i = 0; i < lines.length; i++) ['${i + 1}.', lines[i]],
          ],
          widths: const {0: pw.FixedColumnWidth(24), 1: pw.FlexColumnWidth()},
          left: 1,
          size: 8,
        ),
    ];
  }

  // ---- informacje o instalacji ----
  List<pw.Widget> information() {
    List<pw.Widget> section(String title, String value) => [
      pw.SizedBox(height: 8),
      bar(title, size: 10),
      pw.Text(value.isEmpty ? 'Brak' : value, style: normal),
    ];
    pw.TableRow signed(String name, String cert, String role) => pw.TableRow(
      children: [
        for (final v in [name, cert, role, ''])
          pw.Container(
            height: 60,
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.all(3),
            child: pw.Text(v, style: small, textAlign: pw.TextAlign.center),
          ),
      ],
    );
    return [
      mark('informacje'),
      bar('Informacje o instalacji', size: 12),
      labelled('Nazwisko inspektora', protocol.supervisor),
      labelled('Opis prac instalacyjnych', protocol.text('works')),
      pw.SizedBox(height: 8),
      bar('Osoby wykonujące pomiary', size: 10),
      pw.Table(
        border: pw.TableBorder.all(width: .5),
        children: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey400),
            children: [
              for (final h in [
                'Imię i nazwisko',
                'Numer uprawnień',
                'Stanowisko',
                'Podpis',
              ])
                pw.Padding(
                  padding: const pw.EdgeInsets.all(3),
                  child: pw.Center(
                    child: pw.Text(
                      h,
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          signed(
            protocol.inspector,
            protocol.text('inspectorCert'),
            'Wykonujący',
          ),
          signed(
            protocol.supervisor,
            protocol.text('supervisorCert'),
            'Sprawdzający',
          ),
          if (protocol.signed case final sign?)
            pw.TableRow(
              children: [
                for (final v in [sign.name, sign.date, 'Odbiorca'])
                  pw.Container(
                    height: 60,
                    alignment: pw.Alignment.center,
                    padding: const pw.EdgeInsets.all(3),
                    child: pw.Text(
                      v,
                      style: small,
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                pw.Container(
                  height: 60,
                  padding: const pw.EdgeInsets.all(3),
                  child: pw.SvgImage(svg: sign.svg),
                ),
              ],
            ),
        ],
      ),
      if (protocol.signed != null) ...[
        pw.SizedBox(height: 3),
        pw.Text(signatureScope, style: small),
        pw.Text(
          privacyNotice(
            [company, setting('address')].where((s) => s.isNotEmpty).join(', '),
          ),
          style: small,
        ),
      ],
      pw.SizedBox(height: 8),
      bar('Identyfikacja użytych przyrządów', size: 10),
      grid(
        ['Producent i model', 'Numer seryjny'],
        [
          [protocol.meter, protocol.text('meterSerial')],
        ],
        left: null,
        size: 8,
      ),
      ...section('Uwagi do orzeczenia', protocol.notes),
      ...section('Ograniczenia przy pomiarach', protocol.text('limitations')),
      ...section(
        'Niezgodności z aktualnie obowiązującymi normami',
        protocol.text('deviations'),
      ),
    ];
  }

  List<pw.Widget> statistics() {
    final tests = <(String, List<Verdict>)>[
      (loopTitle, [for (final r in all) r.a.loop]),
      if (rcds.isNotEmpty) (rcdTitle, [for (final r in rcds) r.a.rcd!]),
      (isoTitle, [for (final r in all) r.a.insulation]),
    ];
    final verdicts = [for (final r in all) r.a.verdict];
    int count(List<Verdict> list, Verdict v) =>
        list.where((e) => e == v).length;
    pw.Widget item(String text) =>
        pw.Bullet(text: text, style: normal, bulletSize: 3);
    return [
      mark('statystyki'),
      bar('Statystyki', size: 12),
      for (var i = 0; i < tests.length; i++) ...[
        pw.Text('${i + 1}. ${tests[i].$1}', style: strong),
        pw.SizedBox(height: 3),
        item('Punktów pomiarowych: ${tests[i].$2.length}'),
        item('Pozytywnych wyników: ${count(tests[i].$2, Verdict.ok)}'),
        pw.SizedBox(height: 6),
      ],
      pw.Text('Podsumowanie:', style: strong),
      pw.SizedBox(height: 3),
      item('Obwodów: ${all.length}'),
      item('Obwodów 1-fazowych: ${all.where((r) => r.c.phases == 1).length}'),
      item('Obwodów 3-fazowych: ${all.where((r) => r.c.phases == 3).length}'),
      item('Pozytywnych: ${count(verdicts, Verdict.ok)}'),
      item('Negatywnych: ${count(verdicts, Verdict.fail)}'),
      item('Nieustalonych: ${count(verdicts, Verdict.incomplete)}'),
      item('Liczba uwag: ${all.where((r) => r.c.note.isNotEmpty).length}'),
      item(
        'Przebadano pomieszczeń / rozdzielnic: ${rooms.where((r) => r.isNotEmpty).length}',
      ),
    ];
  }

  List<pw.Widget> deadlines() => [
    mark('terminy'),
    bar('Zalecane terminy kolejnych badań', size: 12),
    for (final (name, indent) in [
      ('1. Obiekt', 0.0),
      for (final t in titles) ('- $t', 14.0),
    ])
      pw.Padding(
        padding: pw.EdgeInsets.only(left: indent, bottom: 2),
        child: pw.Row(
          children: [
            pw.Expanded(child: pw.Text(name, style: normal)),
            pw.Text(next, style: normal),
          ],
        ),
      ),
  ];

  final chapters = <(String, String)>[
    ('Wyniki pomiarowe', 'wyniki'),
    for (final t in titles) ('      $t', t),
    ('Legenda', 'legenda'),
    ('Warunki prób i kryteria oceny', 'warunki'),
    ('Akty prawne', 'akty'),
    if (attachments.isNotEmpty) ('Załączniki', 'zalaczniki'),
    ('Informacje o instalacji', 'informacje'),
    ('Statystyki', 'statystyki'),
    ('Zalecane terminy kolejnych badań', 'terminy'),
  ];

  List<pw.Widget> contents() => [
    bar('Spis treści', size: 12),
    for (final (title, key) in chapters)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(title, style: normal),
            pw.Expanded(
              child: pw.Container(
                margin: const pw.EdgeInsets.fromLTRB(4, 0, 4, 2),
                height: .5,
                color: PdfColors.grey600,
              ),
            ),
            pw.Text('${pages[key] ?? ''}', style: normal),
          ],
        ),
      ),
  ];

  pw.Widget footer(pw.Context c) => pw.Padding(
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

  pw.Widget header(pw.Context _) => pw.Container(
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

  void cover(pw.Widget child) => doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      build: (c) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Expanded(child: child),
          footer(c),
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
        pw.SizedBox(height: 30),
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
            ],
          ),
        ),
      ],
    ),
  );

  List<pw.Widget> attached() => [
    for (var i = 0; i < attachments.length; i++) ...[
      if (i > 0) pw.NewPage(),
      if (i == 0) mark('zalaczniki'),
      bar('Załączniki', size: 12),
      pw.SizedBox(
        height: 620,
        width: double.infinity,
        child: pw.Image(
          pw.MemoryImage(attachments[i].$2),
          fit: pw.BoxFit.contain,
        ),
      ),
      pw.Center(child: pw.Text(attachments[i].$1, style: small)),
    ],
  ];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      maxPages: 300,
      header: header,
      footer: footer,
      build: (_) => [
        ...results(),
        pw.NewPage(),
        ...legend(),
        pw.NewPage(),
        ...criteria(),
        pw.NewPage(),
        ...acts(),
        if (attachments.isNotEmpty) ...[pw.NewPage(), ...attached()],
        pw.NewPage(),
        ...information(),
        pw.NewPage(),
        ...statistics(),
        pw.NewPage(),
        ...deadlines(),
        pw.NewPage(),
        ...contents(),
      ],
    ),
  );
  return doc.save();
}
