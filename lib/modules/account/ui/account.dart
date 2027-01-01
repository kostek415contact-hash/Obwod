import 'package:flutter/material.dart';

import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/databases/ui/databases_screen.dart';
import 'package:obwod/modules/sync/ui/sync_screen.dart';
import 'package:obwod/modules/users/data/users.dart';

String accountLabel(AppData app) =>
    app.sync.loggedIn ? app.sync.email : 'niezalogowany';

Future<void> openSync(BuildContext context, AppData app) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => LiveView(app.revision, () => SyncScreen(app)),
  ),
);

Future<void> openDatabases(BuildContext context, AppData app) => Navigator.push(
  context,
  MaterialPageRoute<void>(builder: (_) => DatabasesScreen(app.databases!)),
);

/// Przycisk z podpisem i wartością: konto albo baza.
class AccountTile extends StatelessWidget {
  const AccountTile(this.label, this.value, this.onTap, {super.key});
  final String label, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel od dołu na telefonie: synchronizacja, wylogowanie i przełączanie baz.
Future<void> showAccountSheet(BuildContext context, AppData app) async {
  final databases = app.databases;
  final choice = await showSheet<String>(
    context,
    (c) => SheetFrame(
      title: 'Konto',
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Zamknij'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(accountLabel(app)),
          if (app.sync.loggedIn)
            Text(roleNames[app.sync.role] ?? app.sync.role),
          const SizedBox(height: 8),
          if (app.sync.loggedIn) ...[
            FilledButton.icon(
              onPressed: () => Navigator.pop(c, 'sync'),
              icon: const Icon(Icons.sync),
              label: const Text('Synchronizuj teraz'),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton(
            onPressed: () => Navigator.pop(c, 'server'),
            child: Text(
              app.sync.loggedIn ? 'Synchronizacja i wylogowanie' : 'Zaloguj',
            ),
          ),
          if (databases != null) ...[
            const SizedBox(height: 16),
            const Text(
              'Baza danych',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            for (final e in databases.list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.name),
                subtitle: Text(e.id == databases.mainId ? 'główna' : 'testowa'),
                trailing: e.id == databases.activeId
                    ? const Icon(Icons.check)
                    : TextButton(
                        onPressed: () => Navigator.pop(c, 'db:${e.id}'),
                        child: const Text('Włącz'),
                      ),
              ),
            OutlinedButton(
              onPressed: () => Navigator.pop(c, 'manage'),
              child: const Text('Zarządzaj bazami'),
            ),
          ],
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'sync') {
    await app.syncNow();
  } else if (choice == 'server') {
    await openSync(context, app);
  } else if (choice == 'manage') {
    await openDatabases(context, app);
  } else {
    databases!.select(choice.substring(3));
  }
}
