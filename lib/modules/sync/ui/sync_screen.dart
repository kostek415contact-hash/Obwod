import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/ui/pairing_screen.dart';
import 'package:obwod/modules/server/ui/server_screen.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:obwod/modules/users/ui/users_screen.dart';
import 'package:obwod/modules/sync/ui/login_form.dart';

const _kindNames = {
  'client': 'Klient',
  'item': 'Cennik',
  'quote': 'Wycena',
  'protocol': 'Protokół',
  'shopping': 'Zakupy',
  'visit': 'Opis pracy',
  'board': 'Rozdzielnica',
  'payment': 'Wpłata',
  'job': 'Zlecenie',
  'stock': 'Magazyn',
  'photo': 'Zdjęcie',
  'company': 'Dane firmy',
  'preset': 'Zestaw punktów lub miernik',
};

class SyncScreen extends StatefulWidget {
  const SyncScreen(this.app, {super.key});
  final AppData app;
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Synchronizacja')),
    body: ListenableBuilder(
      listenable: Listenable.merge([
        widget.app.syncStatus,
        widget.app.revision,
      ]),
      builder: (context, _) {
        final sync = widget.app.sync;
        final conflicts = sync.conflicts();
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (!sync.loggedIn) ...[
              const Text(
                'Konta pracowników zakłada właściciel w programie. Po zalogowaniu '
                'dane z tego urządzenia zostaną wysłane na serwer.',
              ),
              LoginForm(widget.app),
            ] else ...[
              ListTile(
                title: Text(sync.email),
                subtitle: Text(
                  '${sync.server}\nRola: ${roleNames[sync.role] ?? sync.role}',
                ),
              ),
              if (sync.role == 'owner')
                ListTile(
                  leading: const Icon(Icons.group),
                  title: const Text('Pracownicy i uprawnienia'),
                  subtitle: sync.managesUsers
                      ? null
                      : const Text(
                          'Serwer ma starszą wersję. Zaktualizuj go: obwod-update',
                        ),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: sync.managesUsers,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => UsersScreen(widget.app)),
                  ),
                ),
              SwitchListTile(
                title: const Text('Synchronizuj automatycznie'),
                subtitle: const Text('Po każdej zmianie i co 2 minuty'),
                value: widget.app.settings.get('sync.auto') != '0',
                onChanged: (v) => setState(
                  () => widget.app.settings.set('sync.auto', v ? '1' : '0'),
                ),
              ),
              if (widget.app.heldDeletes > 0)
                Card(
                  child: ListTile(
                    title: Text(
                      'Wstrzymane usunięcia: ${widget.app.heldDeletes}',
                    ),
                    subtitle: const Text(
                      'Dużo rekordów ma zostać usuniętych naraz.',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        if (!await confirm(
                          context,
                          'Usunąć ${widget.app.heldDeletes} rekordów na '
                          'urządzeniu lub serwerze?',
                        )) {
                          return;
                        }
                        await widget.app.syncNow(confirmDeletes: true);
                      },
                      child: const Text('Potwierdź'),
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: () => widget.app.syncNow(),
                icon: const Icon(Icons.sync),
                label: const Text('Synchronizuj teraz'),
              ),
              TextButton(
                onPressed: () => setState(sync.logout),
                child: const Text('Wyloguj (dane zostają na urządzeniu)'),
              ),
            ],
            if (sync.loggedIn)
              ListTile(
                leading: const Icon(Icons.qr_code_2),
                title: const Text('Połącz telefon (kod QR)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PairingScreen(widget.app),
                  ),
                ),
              ),
            if (canRunServer)
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: const Text('Serwer na tym komputerze'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ServerScreen(widget.app),
                    ),
                  );
                  if (mounted) setState(() {});
                },
              ),
            const SizedBox(height: 8),
            Text(widget.app.syncStatus.value),
            if (sync.backupFiles().isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  final file = sync.backupFiles().first;
                  final bytes = await file.readAsBytes();
                  if (context.mounted) {
                    await deliverFile(
                      context,
                      file.uri.pathSegments.last,
                      bytes,
                      'application/octet-stream',
                    );
                  }
                },
                icon: const Icon(Icons.history),
                label: Text(
                  'Zapisz ostatnią kopię automatyczną (jest: ${sync.backupFiles().length})',
                ),
              ),
            if (conflicts.isNotEmpty) ...[
              const Divider(height: 32),
              const Text('Odłożone zmiany (obowiązuje wersja z serwera)'),
              for (final c in conflicts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${_kindNames[c.kind]}: ${c.title}'),
                  subtitle: Text(c.reason),
                  trailing: Wrap(
                    children: [
                      TextButton(
                        onPressed: () async {
                          if (!await confirm(
                            context,
                            'Przywrócić swoją wersję? Zastąpi cały dokument, także '
                            'zmiany innych osób.',
                          )) {
                            return;
                          }
                          setState(() => sync.restore(c));
                          widget.app.revision.value++;
                        },
                        child: const Text('Przywróć'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Odrzuć',
                        onPressed: () => setState(() => sync.dismiss(c)),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
