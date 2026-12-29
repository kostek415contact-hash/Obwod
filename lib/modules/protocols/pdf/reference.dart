import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/pdf/context.dart';

/// Tablica 41.1 (PN-HD 60364-4-41): najdłuższe czasy wyłączenia w sekundach.
const disconnectionTimes = [
  ['System', '50-120 V', '120-230 V', '230-400 V', 'ponad 400 V'],
  ['', 'a.c. / d.c.', 'a.c. / d.c.', 'a.c. / d.c.', 'a.c. / d.c.'],
  ['TN / IT', '0,8 / *', '0,4 / 1', '0,2 / 0,4', '0,1 / 0,1'],
  ['TT', '0,3 / *', '0,2 / 0,4', '0,07 / 0,2', '0,04 / 0,1'],
];

/// legenda
List<pw.Widget> legendSection(PdfContext x) {
  final rcds = x.rcds;
  final continuity = x.continuity;
  final rcdTitle = x.rcdTitle;
  final isoTitle = x.isoTitle;
  final peTitle = x.peTitle;
  final mark = x.mark;
  final bar = x.bar;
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
    for (final net in x.loopNets)
      ...part(x.loopTitle(net), [
        'Wyłącznik: nazwa elementu zabezpieczającego obwód',
        'Typ: charakterystyka zabezpieczenia',
        'In [A]: prąd znamionowy zabezpieczenia',
        'Ia [A]: prąd powodujący wyzwolenie zabezpieczenia (B 5×In, C 10×In, D 20×In)',
        if (x.all.any((r) => isFuse(r.c.type)))
          'gG: Ia z tablicy dla czasu 0,4 s, a „gG 5s” dla czasu 5 s',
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
      ...part(peTitle, [
        'R [Ω]: zmierzona rezystancja przewodu ochronnego',
        if (x.protocol.peMax case final limit?)
          'Ocena pozytywna, gdy R ≤ ${formatNumber(limit)} Ω (wartość '
              'przyjęta przez wykonującego pomiary)',
      ]),
  ];
}

/// warunki i kryteria
List<pw.Widget> criteriaSection(PdfContext x) {
  final protocol = x.protocol;
  final tn = x.nets.where((n) => n != 'TT').join(', ');
  final mark = x.mark;
  final grid = x.grid;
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
    if (x.nets.contains('TT')) ...[
      text('Układ TT z wyłącznikiem RCD (PN-HD 60364-4-41, pkt 411.5.3):'),
      formula('RA × IΔn ≤ 50 V'),
      text('Układ TT z zabezpieczeniem nadprądowym (pkt 411.5.4):'),
      formula('Zs × Ia ≤ U0'),
    ],
    if (tn.isNotEmpty) ...[
      text('Układ $tn (PN-HD 60364-4-41, pkt 411.4.4):'),
      formula('Zs × Ia ≤ U0'),
    ],
    if (protocol.strict)
      text('Uwzględniono nagrzewanie przewodów: Zs zmierzona ≤ 2/3 × U0 / Ia.'),
    pw.Text(
      'Zs: impedancja pętli zwarcia [Ω]; Ia: prąd samoczynnego zadziałania w wymaganym '
      'czasie [A]; U0: napięcie przewodu fazowego względem ziemi [V]; RA: rezystancja '
      'uziemienia i przewodu ochronnego [Ω]; IΔn: znamionowy prąd różnicowy [A].',
      style: small,
    ),
    pw.SizedBox(height: 14),
    pw.Text('Rezystancja izolacji (PN-HD 60364-6, tablica 6.1)', style: strong),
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
    grid(null, disconnectionTimes, left: null, size: 8),
    pw.Text(
      '* wyłączenie może być wymagane z innych powodów niż ochrona przed porażeniem',
      style: small,
    ),
  ];
}

List<pw.Widget> actsSection(PdfContext x) {
  final protocol = x.protocol;
  final mark = x.mark;
  final bar = x.bar;
  final grid = x.grid;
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
