import 'package:flutter/material.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/merge.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

String _title(Circuit c) =>
    [c.symbol, c.name, c.room].where((s) => s.isNotEmpty).join(' · ');

/// Co w punkcie zmierzono, żeby dało się go rozpoznać bez nazwy.
String _readings(Circuit c) {
  final parts = [
    if (c.zs != null) 'Zs ${formatNumber(c.zs)} Ω',
    if (c.iso.isNotEmpty || c.riso != null) 'izolacja',
    if (c.rcdTime != null || c.rcdTrip != null)
      'RCD ${[if (c.rcdTime != null) '${formatNumber(c.rcdTime)} ms', if (c.rcdTrip != null) '${formatNumber(c.rcdTrip)} mA'].join(', ')}',
    if (c.pe != null) 'R PE ${formatNumber(c.pe)} Ω',
  ];
  return parts.isEmpty ? 'bez odczytów' : parts.join(' · ');
}

/// Wybór punktów, potem tego, który zostaje, i dopiero wtedy łączenie.
Future<void> mergePoints(
  BuildContext context,
  Protocol p,
  void Function(VoidCallback) change,
) async {
  final chosen = <Circuit>{};
  final picked = await showSheet<List<Circuit>>(
    context,
    (c) => StatefulBuilder(
      builder: (c, refresh) => SheetFrame(
        title: 'Które punkty to jeden?',
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Anuluj'),
          ),
          mainButton(c, 'Dalej', () {
            if (chosen.length < 2) return;
            Navigator.pop(c, [
              for (final x in p.ordered)
                if (chosen.contains(x)) x,
            ]);
          }),
        ],
        child: Column(
          children: [
            for (final x in p.ordered)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: chosen.contains(x),
                onChanged: (v) =>
                    refresh(() => v! ? chosen.add(x) : chosen.remove(x)),
                title: Text(_title(x).isEmpty ? 'Punkt' : _title(x)),
                subtitle: Text(_readings(x)),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked == null || !context.mounted) return;

  var kept = picked.first;
  List<Circuit> rest() => [
    for (final x in picked)
      if (x != kept) x,
  ];
  final go = await showSheet<bool>(
    context,
    (c) => StatefulBuilder(
      builder: (c, refresh) {
        final conflicts = mergeConflicts(kept, rest());
        return SheetFrame(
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
                      label: Text(_title(x).isEmpty ? _readings(x) : _title(x)),
                      selected: x == kept,
                      onSelected: (_) => refresh(() => kept = x),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                conflicts.isEmpty
                    ? 'Wyniki się nie powtarzają: wszystkie przejdą do '
                          'jednego punktu.'
                    : 'Te wyniki są różne. Zostanie pierwszy, reszta przepadnie:',
              ),
              for (final x in conflicts)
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
        );
      },
    ),
  );
  if (go != true || !context.mounted) return;
  change(() => mergeCircuits(p, kept, rest()));
}
