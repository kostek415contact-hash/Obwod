import 'package:flutter/material.dart';

import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

/// Krok, w którym poprawia się brak.
int stepOf(Gap g) {
  if (g.text.startsWith('Brak pomiaru') ||
      g.text.startsWith('Brak badania') ||
      g.text.startsWith('Brak punktów')) {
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
    required this.children,
    super.key,
  });
  final Protocol p;
  final void Function(Gap) onFix;
  final VoidCallback onPdf;

  /// Pola orzeczenia i podpis.
  final List<Widget> children;

  Widget heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  @override
  Widget build(BuildContext context) {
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
