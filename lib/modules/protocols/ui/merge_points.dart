import 'package:flutter/material.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/merge.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

String _title(Circuit c) =>
    [c.symbol, c.name, c.room].where((s) => s.isNotEmpty).join(' · ');

/// Łączy punkty zaznaczone na liście. Gdy wyniki się nie powtarzają, od razu;
/// inaczej pyta, który punkt zostaje. Zwraca false po rezygnacji.
Future<bool> mergePoints(
  BuildContext context,
  Protocol p,
  void Function(VoidCallback) change,
  List<Circuit> picked,
) async {
  var kept = picked.first;
  List<Circuit> rest() => [
    for (final x in picked)
      if (x != kept) x,
  ];
  if (mergeConflicts(kept, rest()).isNotEmpty) {
    final go = await showSheet<bool>(
      context,
      (c) => StatefulBuilder(
        builder: (c, refresh) => SheetFrame(
          title: 'Który punkt zostaje?',
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Anuluj'),
            ),
            mainButton(c, 'Połącz', () => Navigator.pop(c, true)),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final x in picked)
                    ChoiceChip(
                      label: Text(_title(x).isEmpty ? 'Punkt' : _title(x)),
                      selected: x == kept,
                      onSelected: (_) => refresh(() => kept = x),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Te wyniki są różne. Zostanie pierwszy, reszta przepadnie:',
              ),
              for (final x in mergeConflicts(kept, rest()))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${x.label}: zostaje ${x.kept}, '
                    'przepada ${x.dropped.join(' i ')}',
                    style: TextStyle(color: Theme.of(c).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (go != true) return false;
  }
  change(() => mergeCircuits(p, kept, rest()));
  return true;
}
