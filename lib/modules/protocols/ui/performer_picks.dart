import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sets.dart';

const _roles = [('inspector', 'Pomiary wykonał'), ('supervisor', 'Sprawdził')];

/// Wybór osób i miernika do tego protokołu. Widać go zawsze, także przy
/// jednej pozycji, bo starszy protokół może jeszcze nie mieć nikogo.
class PerformerPicks extends StatelessWidget {
  const PerformerPicks(
    this.app,
    this.protocol, {
    super.key,
    required this.change,
    required this.onAdd,
  });

  final AppData app;
  final Protocol protocol;
  final void Function([VoidCallback?]) change;

  /// Otwiera „Dane do protokołów”, gdzie dodaje się osoby i mierniki.
  final VoidCallback onAdd;

  Widget _group(String label, List<Widget> chips) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ...chips,
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Dodaj'),
              onPressed: onAdd,
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = protocol;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (role, label) in _roles)
          _group(label, [
            for (final person in people(app, role))
              ChoiceChip(
                label: Text(person.name),
                selected:
                    (role == 'inspector' ? p.inspector : p.supervisor) ==
                    person.name,
                onSelected: (_) => change(() => usePerson(p, role, person)),
              ),
          ]),
        _group('Miernik', [
          for (final m in meters(app))
            ChoiceChip(
              label: Text(
                [m.name, m.serial].where((s) => s.isNotEmpty).join(', '),
              ),
              selected: p.meter == m.name && p.text('meterSerial') == m.serial,
              onSelected: (_) => change(() => useMeter(p, m)),
            ),
        ]),
      ],
    );
  }
}

/// Pasek nad pomiarami: kto i czym mierzy; dotknięcie zmienia.
class PerformerBar extends StatelessWidget {
  const PerformerBar(
    this.app,
    this.protocol, {
    super.key,
    required this.change,
    required this.onAdd,
  });

  final AppData app;
  final Protocol protocol;
  final void Function([VoidCallback?]) change;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = protocol;
    final meter = [
      p.meter,
      p.text('meterSerial'),
    ].where((s) => s.isNotEmpty).join(', ');
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: TextButton.icon(
          icon: const Icon(Icons.badge_outlined, size: 18),
          label: Text(
            'Mierzy: ${p.inspector.isEmpty ? 'wybierz' : p.inspector}'
            ' · Miernik: ${meter.isEmpty ? 'wybierz' : meter}',
            overflow: TextOverflow.ellipsis,
          ),
          onPressed: () => showSheet<void>(
            context,
            (sheet) => StatefulBuilder(
              builder: (_, refresh) => SheetFrame(
                title: 'Kto i czym mierzy',
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.pop(sheet),
                    child: const Text('Gotowe'),
                  ),
                ],
                child: PerformerPicks(
                  app,
                  p,
                  change: ([update]) {
                    change(update);
                    refresh(() {});
                  },
                  onAdd: () {
                    Navigator.pop(sheet);
                    onAdd();
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
