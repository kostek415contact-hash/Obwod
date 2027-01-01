import 'package:flutter/material.dart';

import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/sync/ui/sync_screen.dart';

/// Pasek ze stanem synchronizacji; dotknięcie otwiera szczegóły.
class SyncBar extends StatefulWidget {
  const SyncBar(this.app, {super.key});
  final AppData app;
  @override
  State<SyncBar> createState() => _SyncBarState();
}

class _SyncBarState extends State<SyncBar> {
  AppData get app => widget.app;

  Future<void> open() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => LiveView(app.revision, () => SyncScreen(app)),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget bar(IconData icon, String text, Color color) => Material(
    color: color,
    child: InkWell(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: app.syncStatus,
    builder: (context, status, _) {
      // bez skonfigurowanego serwera nie ma o czym mówić
      if (app.sync.server.isEmpty) return const SizedBox.shrink();
      final colors = Theme.of(context).colorScheme;
      final conflicts = app.sync.conflicts().length;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (conflicts > 0)
            bar(
              Icons.warning_amber,
              'Odłożone zmiany: $conflicts. Twoja wersja nie jest na serwerze, '
              'dotknij, aby zobaczyć.',
              colors.errorContainer,
            ),
          if (!app.sync.loggedIn)
            bar(
              Icons.cloud_off,
              'Nie zalogowano: pracujesz na lokalnej kopii',
              colors.tertiaryContainer,
            )
          else if (status.isNotEmpty)
            app.syncProblem || app.heldDeletes > 0
                ? bar(Icons.cloud_off, status, colors.errorContainer)
                : bar(
                    Icons.cloud_done_outlined,
                    status,
                    colors.surfaceContainer,
                  ),
        ],
      );
    },
  );
}
