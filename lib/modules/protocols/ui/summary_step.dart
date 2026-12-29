import 'package:flutter/material.dart';

import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/surveys.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';

/// Krok, w którym poprawia się brak.
int stepOf(Gap g) {
  if (g.text.startsWith('Brak pomiaru') ||
      g.text.startsWith('Brak badania') ||
      g.text.startsWith('Brak punktów') ||
      g.text.startsWith('Porównaj z miernikiem')) {
    return 2;
  }
  if (g.text.contains('nieocenione')) return 1;
  if (g.text.contains('brakuje pomiarów')) return 3;
  if (g.text.startsWith('Brak daty')) return 5;
  return 0;
}

/// Ostatni krok: co jest źle, czego brakuje, orzeczenie i wydruk.
class SummaryStep extends StatelessWidget {
  const SummaryStep(
    this.p, {
    required this.onFix,
    required this.onPdf,
    required this.onStep,
    required this.children,
    super.key,
  });
  final Protocol p;
  final void Function(Gap) onFix;
  final VoidCallback onPdf;
  final void Function(int) onStep;

  /// Pola orzeczenia i podpis.
  final List<Widget> children;

  Widget heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  /// Wiersz z przyciskiem prowadzącym do miejsca poprawki.
  Widget row(String text, String? label, VoidCallback? action) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Expanded(child: Text(text)),
        if (label != null) ...[
          const SizedBox(width: 8),
          OutlinedButton(onPressed: action, child: Text(label)),
        ],
      ],
    ),
  );

  Widget wide(BuildContext context) {
    final points = [
      for (final c in p.ordered)
        if (explain(p, c).isNotEmpty) c,
    ];
    final bad = faults(p);
    final missing = gaps(p);
    final verdict = p.verdict;
    return TwoColumns(
      [
        Section('Usterki: ${bad.length}', [
          if (bad.isEmpty) const Text('Brak usterek w wynikach.'),
          // najpierw punkty (w tej samej kolejności), potem badania
          for (final (i, line) in bad.indexed)
            if (i < points.length)
              row(line, 'Popraw', () => onFix((text: line, circuit: points[i])))
            else
              () {
                final s = surveysOf(p)
                    .where((s) => line.startsWith(s.title))
                    .firstOrNull;
                return row(
                  line,
                  s == null ? null : 'Pokaż',
                  s == null ? null : () => onStep(isInspection(s) ? 1 : 3),
                );
              }(),
        ]),
        if (missing.isNotEmpty)
          Section('Do uzupełnienia przed PDF: ${missing.length}', [
            for (final g in missing) row(g.text, 'Uzupełnij', () => onFix(g)),
          ]),
      ],
      [
        Section('Orzeczenie i zalecenia', [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(verdictIcon(verdict), color: verdictColor(verdict)),
            title: Text(verdict.label),
            subtitle: const Text('Ocena z wyników'),
          ),
          ...children,
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onPdf,
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Utwórz PDF'),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= railFrom) return wide(context);
    final bad = faults(p);
    final missing = gaps(p);
    final verdict = p.verdict;
    return Narrow(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: [
          heading(context, 'Ocena z wyników'),
          Card(
            child: ListTile(
              leading: Icon(verdictIcon(verdict), color: verdictColor(verdict)),
              title: Text(verdict.label),
            ),
          ),
          if (bad.isNotEmpty) ...[
            heading(context, 'Usterki: ${bad.length}'),
            for (final line in bad)
              Card(child: ListTile(dense: true, title: Text(line))),
          ],
          if (missing.isNotEmpty) ...[
            heading(context, 'Do uzupełnienia przed PDF: ${missing.length}'),
            for (final g in missing)
              Card(
                child: ListTile(
                  dense: true,
                  title: Text(g.text),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onFix(g),
                ),
              ),
          ],
          heading(context, 'Orzeczenie i zalecenia'),
          ...children,
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onPdf,
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Utwórz PDF'),
          ),
        ],
      ),
    );
  }
}
