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
      final rows = earthRows(p);
      result.add(
        x.grid(
          ['Lp.', 'Uziom', 'RE [Ω]', 'Kp', 'R [Ω]', 'Ra [Ω]', 'Ocena'],
          [
            for (final (n, r) in rows.indexed)
              [
                '${n + 1}',
                r.name,
                r.get('r'),
                r.get('kp'),
                formatNumber(r.corrected),
                r.get('ra'),
                switch (r.verdict) {
                  Verdict.ok => 'Pozytywna',
                  Verdict.fail => 'NEGATYWNA',
                  Verdict.incomplete => 'Brak danych',
                },
              ],
          ],
          widths: const {
            0: pw.FixedColumnWidth(20),
            1: pw.FlexColumnWidth(3),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1),
            4: pw.FlexColumnWidth(1),
            5: pw.FlexColumnWidth(1),
            6: pw.FlexColumnWidth(1.4),
          },
          left: 1,
        ),
      );
      result
        ..add(pw.SizedBox(height: 4))
        ..add(
          pw.Text(
            'RE: zmierzona rezystancja uziemienia; Kp: współczynnik poprawkowy; '
            'R = RE × Kp; Ra: wartość wymagana. Ocena pozytywna, gdy R ≤ Ra.',
            style: small,
          ),
        );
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
