import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/protocols/data/protocols.dart';

import 'package:obwod/modules/protocols/pdf/context.dart';

const _marks = {'C': 'C', 'NC': 'NC', 'ND': 'nie dotyczy'};

/// Oględziny, ocena stanu i opisy dodane do protokołu.
List<pw.Widget> surveysSection(PdfContext x) {
  final p = x.protocol;
  final result = <pw.Widget>[];
  for (final (i, s) in surveysOf(p).indexed) {
    if (i > 0) result.add(pw.SizedBox(height: 14));
    result
      ..add(pw.NewPage(freeSpace: 120))
      ..add(x.mark('survey:${s.id}'))
      ..add(x.bar(s.title, size: 10));
    if (s.table) {
      result.add(switch (s.id) {
        'cables' => _cables(x),
        'earth' => _earth(x),
        'other' => _other(x),
        _ => _machines(x, s.id),
      });
      result.add(pw.SizedBox(height: 4));
      result.add(
        pw.Text(
          s.id == 'other'
              ? 'Wartości w jednostkach z przyrządu lub programu źródłowego; '
                    'ocenę wpisał wykonujący.'
              : s.id != 'earth'
              ? 'U: napięcie probiercze; Ra: wartość wymagana. Ocena pozytywna, '
                    'gdy każdy wynik jest nie mniejszy niż Ra.'
              : 'RE: zmierzona rezystancja uziemienia; Kp: współczynnik '
                    'sezonowych zmian rezystywności gruntu; R = RE × Kp; Ra: '
                    'wartość wymagana. Ocena pozytywna, gdy R ≤ Ra.',
          style: small,
        ),
      );
      if (s.id == 'earth') {
        if (p.forms['earth.soil'] case final soil?) {
          result.add(x.labelled('Stan gruntu w czasie pomiaru', soil));
        }
      }
      for (final f in s.fields) {
        if (p.forms['${s.id}.${f.key}'] case final value?) {
          result.add(x.labelled(f.label, value));
        }
      }
    } else if (s.isChecklist) {
      result
        ..add(
          x.grid(
            ['Lp.', 'Wyszczególnienie', 'Zgodność', 'Uwagi'],
            [
              for (final (n, (id, text)) in surveyItems(p, s).indexed)
                [
                  '${n + 1}',
                  text,
                  _marks[p.forms['${s.id}.$id']] ?? '',
                  p.forms['${s.id}.$id.n'] ?? '',
                ],
            ],
            widths: const {
              0: pw.FixedColumnWidth(20),
              1: pw.FlexColumnWidth(4),
              2: pw.FixedColumnWidth(48),
              3: pw.FlexColumnWidth(2),
            },
            left: 1,
          ),
        )
        ..add(pw.SizedBox(height: 4))
        ..add(pw.Text('C: zgodne, NC: niezgodne.', style: small))
        ..add(pw.SizedBox(height: 4))
        ..add(
          x.labelled('Ocena końcowa', switch (surveyVerdict(p, s)!) {
            Verdict.ok => 'Pozytywna',
            Verdict.fail => 'NEGATYWNA',
            Verdict.incomplete => 'Nie ustalono: są nieocenione punkty',
          }),
        );
      if (p.forms['${s.id}.remarks'] case final remarks?) {
        result.add(x.labelled('Uwagi', remarks));
      }
    } else {
      final rows = <List<String>>[
        if (s.id == 'supply') ['Układ sieci', p.usedNetworks.join(', ')],
        for (final f in s.fields)
          if (p.forms['${s.id}.${f.key}'] case final value?) [f.label, value],
      ];
      result.add(
        rows.isEmpty
            ? pw.Text('Brak danych', style: normal)
            : x.grid(
                null,
                rows,
                widths: const {
                  0: pw.FlexColumnWidth(2),
                  1: pw.FlexColumnWidth(3),
                },
                left: 1,
                size: 8,
              ),
      );
    }
  }
  return result;
}

String _ocena(Verdict v) => switch (v) {
  Verdict.ok => 'Pozytywna',
  Verdict.fail => 'NEGATYWNA',
  Verdict.incomplete => 'Brak danych',
};

pw.Widget _earth(PdfContext x) => x.grid(
  ['Lp.', 'Uziom', 'Wykonanie', 'RE [Ω]', 'Kp', 'R [Ω]', 'Ra [Ω]', 'Ocena'],
  [
    for (final (n, r) in earthRows(x.protocol).indexed)
      [
        '${n + 1}',
        r.name,
        '${electrodes[r.get('typ')] ?? ''}'
            '${r.asHorizontal ? ' (Kp jak dla poziomego)' : ''}',
        r.get('r'),
        r.kp,
        formatNumber(r.corrected),
        r.get('ra'),
        _ocena(r.verdict),
      ],
  ],
  widths: const {
    0: pw.FixedColumnWidth(18),
    1: pw.FlexColumnWidth(2.2),
    2: pw.FlexColumnWidth(2.2),
    3: pw.FlexColumnWidth(1),
    4: pw.FlexColumnWidth(0.8),
    5: pw.FlexColumnWidth(1),
    6: pw.FlexColumnWidth(1),
    7: pw.FlexColumnWidth(1.6),
  },
  left: 1,
);

pw.Widget _cables(PdfContext x) => x.grid(
  ['Lp.', 'Kabel', 'Typ', 'U [V]', 'Wyniki [MΩ]', 'Ra [MΩ]', 'Ocena'],
  [
    for (final (n, r) in cableRows(x.protocol).indexed)
      [
        '${n + 1}',
        r.name,
        r.get('typ'),
        r.get('u'),
        [
          for (final pair in r.pairs)
            '$pair: ${r.get(pair).isEmpty ? '-' : r.get(pair)}',
        ].join(', '),
        r.get('ra'),
        _ocena(r.verdict),
      ],
  ],
  widths: const {
    0: pw.FixedColumnWidth(18),
    1: pw.FlexColumnWidth(2),
    2: pw.FlexColumnWidth(1.6),
    3: pw.FlexColumnWidth(0.8),
    4: pw.FlexColumnWidth(4),
    5: pw.FlexColumnWidth(0.9),
    6: pw.FlexColumnWidth(1.5),
  },
  left: 1,
);

pw.Widget _other(PdfContext x) => x.grid(
  ['Lp.', 'Badany punkt', 'Rodzaj', 'Wartości', 'Ocena'],
  [
    for (final (n, r) in otherRows(x.protocol).indexed)
      [
        '${n + 1}',
        r.name,
        r.get('rodzaj'),
        [
          for (final (label, value) in r.values)
            label.isEmpty ? value : '$label: $value',
        ].join('\n'),
        _ocena(r.verdict),
      ],
  ],
  widths: const {
    0: pw.FixedColumnWidth(18),
    1: pw.FlexColumnWidth(2),
    2: pw.FlexColumnWidth(1.5),
    3: pw.FlexColumnWidth(4),
    4: pw.FlexColumnWidth(1),
  },
);

pw.Widget _machines(PdfContext x, String survey) => x.grid(
  ['Lp.', 'Urządzenie', 'Rodzaj, typ', 'U [V]', 'Wyniki [MΩ]', 'Ra', 'Ocena'],
  [
    for (final (n, r) in machineRows(x.protocol, survey).indexed)
      [
        '${n + 1}',
        r.name,
        [
          machineKinds[survey]![r.kind]!,
          r.get('typ'),
        ].where((s) => s.isNotEmpty).join(', '),
        r.voltage,
        [
          for (final pair in r.pairs)
            '$pair: ${r.get(pair).isEmpty ? '-' : r.get(pair)}',
        ].join(', '),
        r.required,
        _ocena(r.verdict),
      ],
  ],
  widths: const {
    0: pw.FixedColumnWidth(18),
    1: pw.FlexColumnWidth(1.6),
    2: pw.FlexColumnWidth(1.8),
    3: pw.FlexColumnWidth(0.8),
    4: pw.FlexColumnWidth(4),
    5: pw.FlexColumnWidth(0.6),
    6: pw.FlexColumnWidth(1.4),
  },
  left: 1,
);
