import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/surveys.dart';

const stepNames = [
  'Dane',
  'Oględziny',
  'Pomiary',
  'Inne pomiary',
  'Zdjęcia',
  'Podsumowanie',
];

/// Krótki stan kroku obok jego nazwy; pusty, gdy nie ma czego pokazać.
String stepMark(Protocol p, int step) {
  switch (step) {
    case 1:
      var all = 0, left = 0;
      for (final s in surveysOf(p).where(isInspection)) {
        all += s.items.length;
        left += unrated(p, s);
      }
      return all == 0 ? '' : '${all - left}/$all';
    case 2:
      if (p.circuits.isEmpty) return '';
      final done = p.circuits
          .where((c) => missingReadings(p, c).isEmpty)
          .length;
      return '$done/${p.circuits.length}';
    case 3:
      final n = surveysOf(p).where((s) => !isInspection(s)).length;
      return n == 0 ? '' : '$n';
    case 4:
      return p.pictures.isEmpty ? '' : '${p.pictures.length}';
    case 5:
      return faults(p).isEmpty ? '' : '!';
    default:
      return '';
  }
}

/// Numerowane kroki protokołu; na wąskim ekranie przewijane w bok.
class StepBar extends StatelessWidget implements PreferredSizeWidget {
  const StepBar(this.p, this.controller, {super.key});
  final Protocol p;
  final TabController controller;

  @override
  Size get preferredSize => const Size.fromHeight(kTextTabBarHeight);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return TabBar(
      controller: controller,
      isScrollable: !wide,
      tabAlignment: wide ? TabAlignment.fill : TabAlignment.start,
      tabs: [
        for (final (i, name) in stepNames.indexed)
          Tab(
            child: Text(
              [
                '${i + 1}. $name',
                stepMark(p, i),
              ].where((s) => s.isNotEmpty).join('  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }
}

/// Przejście do poprzedniego i następnego kroku.
class StepFooter extends StatelessWidget {
  const StepFooter(this.controller, {super.key});
  final TabController controller;

  @override
  Widget build(BuildContext context) {
    final at = controller.index;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Row(
          children: [
            if (at > 0)
              TextButton.icon(
                onPressed: () => controller.animateTo(at - 1),
                icon: const Icon(Icons.chevron_left),
                label: const Text('Wstecz'),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: at == stepNames.length - 1
                  ? const SizedBox.shrink()
                  : Align(
                      alignment: Alignment.centerRight,
                      // bez tego pasek zająłby cały ekran
                      heightFactor: 1,
                      child: FilledButton.tonal(
                        onPressed: () => controller.animateTo(at + 1),
                        child: Text(
                          'Dalej: ${stepNames[at + 1].toLowerCase()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
