import 'package:flutter/material.dart';

import '../../core/app.dart';
import 'sync_screen.dart';

/// Pasek ze stanem synchronizacji; dotknięcie otwiera szczegóły.
class SyncBar extends StatelessWidget {
  const SyncBar(this.app, {super.key});
  final AppData app;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: app.syncStatus,
    builder: (context, status, _) {
      if (!app.sync.loggedIn || status.isEmpty) return const SizedBox.shrink();
      final colors = Theme.of(context).colorScheme;
      final warning = app.syncProblem || app.heldDeletes > 0;
      return Material(
        color: warning ? colors.errorContainer : colors.surfaceContainer,
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => SyncScreen(app)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Icon(
                  warning ? Icons.cloud_off : Icons.cloud_done_outlined,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
