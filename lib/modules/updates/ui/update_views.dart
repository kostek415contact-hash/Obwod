import 'package:flutter/material.dart';

import 'package:obwod/modules/updates/data/updater.dart';

/// Ikona programu, tytuł i z której wersji na którą.
class UpdateHeader extends StatelessWidget {
  const UpdateHeader(
    this.title, {
    required this.from,
    this.to,
    this.about,
    this.failed = false,
    super.key,
  });
  final String title, from;
  final String? to, about;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/icon/obwod.png',
          width: 72,
          height: 72,
          cacheWidth: 216,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            child: Text(
              to == null ? 'Zainstalowana: $from' : '$from  →  $to',
              style: TextStyle(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        if (about case final text?) ...[
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: failed ? TextStyle(color: colors.error) : null,
          ),
        ],
      ],
    );
  }
}

/// „Co nowego”: punkty z wcięciem, przy długiej liście przewijane.
class ChangeList extends StatelessWidget {
  const ChangeList(this.changes, {super.key});
  final List<String> changes;

  @override
  Widget build(BuildContext context) {
    if (changes.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Co nowego', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (final change in changes)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.bolt,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(child: Text(change)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Postęp instalacji: etapy z ptaszkami, opis i pasek.
class ProgressDialog extends StatelessWidget {
  const ProgressDialog(this.version, this.progress, {super.key});
  final String version;
  final ValueNotifier<Progress> progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text('Aktualizacja do $version'),
        scrollable: true,
        content: ValueListenableBuilder(
          valueListenable: progress,
          builder: (_, p, _) => SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, name) in updateSteps.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          i < p.step
                              ? Icons.check_circle
                              : i == p.step
                              ? Icons.arrow_circle_right
                              : Icons.circle_outlined,
                          size: 20,
                          color: i <= p.step ? colors.primary : colors.outline,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: i == p.step ? FontWeight.w700 : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                LinearProgressIndicator(value: p.done),
                const SizedBox(height: 8),
                Text(p.label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
