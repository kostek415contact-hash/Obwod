import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/step_bar.dart';

/// Od tej szerokości protokół ma menu kroków po lewej i dwie kolumny.
const railFrom = 1150.0;

/// Kroki protokołu w kolumnie po lewej, a pod nimi narzędzia i PDF.
class StepRail extends StatelessWidget {
  const StepRail(
    this.p,
    this.controller, {
    required this.onInstructions,
    required this.onPdf,
    this.onCosting,
    required this.onStructure,
    super.key,
  });
  final Protocol p;
  final TabController controller;
  final VoidCallback onInstructions, onPdf, onStructure;

  /// Null, gdy konto nie widzi cen.
  final VoidCallback? onCosting;

  Widget step(BuildContext context, int i) {
    final scheme = Theme.of(context).colorScheme;
    final on = controller.index == i;
    final mark = stepMark(p, i);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: on ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => controller.animateTo(i),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: on
                      ? scheme.primary
                      : scheme.surfaceContainerHighest,
                  foregroundColor: on ? scheme.onPrimary : scheme.onSurface,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    stepNames[i],
                    style: TextStyle(
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                Text(mark, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: SizedBox(
        width: 232,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  p.number.isEmpty ? 'Protokół' : 'Protokół ${p.number}',
                  style: theme.textTheme.titleMedium,
                ),
                if (p.title.isNotEmpty)
                  Text(p.title, style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    children: [
                      for (var i = 0; i < stepNames.length; i++)
                        step(context, i),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: onStructure,
                  child: const Text('Struktura obiektu'),
                ),
                const SizedBox(height: 6),
                OutlinedButton(
                  onPressed: onInstructions,
                  child: const Text('Instrukcje pomiarów'),
                ),
                if (onCosting != null) ...[
                  const SizedBox(height: 6),
                  OutlinedButton(
                    onPressed: onCosting,
                    child: const Text('Wycena pomiarów'),
                  ),
                ],
                const SizedBox(height: 6),
                FilledButton(onPressed: onPdf, child: const Text('Utwórz PDF')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
