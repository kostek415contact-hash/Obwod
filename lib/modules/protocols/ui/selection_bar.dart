import 'package:flutter/material.dart';

import 'package:obwod/core/ui/ask_fields.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/bulk.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Pasek działań na zaznaczonych punktach: pod tabelą, na telefonie na dole.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    required this.picked,
    required this.wide,
    required this.apply,
    required this.onMerge,
    required this.onRemove,
    required this.onCancel,
    super.key,
  });
  final List<Circuit> picked;
  final bool wide;

  /// Zmiana z możliwością cofnięcia; dostaje opis do pokazania.
  final void Function(String done, VoidCallback run) apply;
  final VoidCallback onMerge, onRemove, onCancel;

  Future<void> protection(BuildContext context) async {
    var type = 'B';
    final v = await showSheet<double>(
      context,
      (c) => StatefulBuilder(
        builder: (c, refresh) => SheetFrame(
          title: 'Zabezpieczenie w ${picked.length} punktach',
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Anuluj'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in protectionTypes.entries)
                    if (t.key != 'inne')
                      ChoiceChip(
                        label: Text(t.value),
                        selected: type == t.key,
                        onSelected: (_) => refresh(() => type = t.key),
                      ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final a in fuseRatings)
                    ActionChip(
                      label: Text('$a A'),
                      onPressed: () => Navigator.pop(c, double.parse(a)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (v == null) return;
    apply('Ustawiono zabezpieczenie', () => setProtection(picked, type, v));
  }

  Future<void> rcd(BuildContext context) async {
    var type = picked.where((c) => c.hasRcd).firstOrNull?.rcdType ?? 'AC';
    final v = await showSheet<(int?,)>(
      context,
      (c) => StatefulBuilder(
        builder: (c, refresh) => SheetFrame(
          title: 'RCD w ${picked.length} punktach',
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Anuluj'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Typ'),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in ['AC', 'A', 'F', 'B', 'B+'])
                    ChoiceChip(
                      label: Text(t),
                      selected: type == t,
                      onSelected: (_) => refresh(() => type = t),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              const Text('Prąd IΔn'),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ma in [10, 30, 100, 300])
                    ActionChip(
                      label: Text('$ma mA'),
                      onPressed: () => Navigator.pop(c, (ma,)),
                    ),
                  ActionChip(
                    label: const Text('Bez RCD'),
                    onPressed: () => Navigator.pop(c, (null,)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (v == null || !context.mounted) return;
    var skipped = 0;
    apply('Ustawiono RCD', () => skipped = setRcd(picked, v.$1, type));
    if (skipped > 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Pominięto $skipped z wpisanym badaniem RCD, żeby go nie '
              'skasować.',
            ),
          ),
        );
    }
  }

  Future<void> place(BuildContext context) async {
    final v = await askFields(
      context,
      'Pomieszczenie dla punktów (${picked.length})',
      {
        'Piętro / część budynku': picked.first.floor,
        'Pomieszczenie': picked.first.room,
      },
    );
    if (v == null) return;
    apply(
      'Przeniesiono punkty',
      () => setPlace(picked, v[0].trim(), v[1].trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final any = picked.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    Widget action(String label, VoidCallback? on) =>
        OutlinedButton(onPressed: on, child: Text(label, maxLines: 1));
    final count = Text(
      'Zaznaczone: ${picked.length}',
      style: Theme.of(context).textTheme.titleSmall,
    );
    final cancel = IconButton(
      onPressed: onCancel,
      tooltip: 'Odznacz wszystko',
      icon: const Icon(Icons.close),
    );
    final actions = [
      action('Zabezpieczenie', any ? () => protection(context) : null),
      action('RCD', any ? () => rcd(context) : null),
      action('Pomieszczenie', any ? () => place(context) : null),
      OutlinedButton(
        onPressed: any ? onRemove : null,
        style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
        child: const Text('Usuń'),
      ),
    ];
    final merge = FilledButton.icon(
      onPressed: picked.length < 2 ? null : onMerge,
      icon: const Icon(Icons.merge),
      label: const Text('Połącz'),
    );
    Widget small(
      IconData icon,
      String label,
      VoidCallback? on, {
      Color? color,
    }) => Expanded(
      child: TextButton(
        onPressed: on,
        style: TextButton.styleFrom(
          foregroundColor: color,
          padding: const EdgeInsets.symmetric(vertical: 4),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [Icon(icon), Text(label, maxLines: 1)],
        ),
      ),
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
        child: wide
            ? Row(
                children: [
                  count,
                  const Spacer(),
                  Flexible(
                    flex: 20,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 6,
                      children: [...actions.take(3), merge, actions.last],
                    ),
                  ),
                  cancel,
                ],
              )
            // na telefonie dwa niskie rzędy, żeby lista została widoczna
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: count),
                      merge,
                      cancel,
                    ],
                  ),
                  const SizedBox(height: 4),
                  // wszystkie cztery widać od razu, bez przewijania
                  Row(
                    children: [
                      for (final (icon, label, on) in [
                        (Icons.electric_bolt, 'Zabezp.', protection),
                        (Icons.shield_outlined, 'RCD', rcd),
                        (Icons.meeting_room_outlined, 'Miejsce', place),
                      ])
                        small(icon, label, any ? () => on(context) : null),
                      small(
                        Icons.delete_outline,
                        'Usuń',
                        any ? onRemove : null,
                        color: scheme.error,
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
