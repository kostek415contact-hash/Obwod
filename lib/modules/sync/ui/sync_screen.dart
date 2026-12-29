import 'package:flutter/material.dart';
import 'package:obwod/core/ui/data_list.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/modules/settings/ui/backup_panel.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/ui/manage_server_screen.dart';
import 'package:obwod/modules/server/ui/new_server_screen.dart';
import 'package:obwod/modules/server/ui/pairing_screen.dart';
import 'package:obwod/modules/server/ui/server_screen.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:obwod/modules/users/ui/devices_screen.dart';
import 'package:obwod/modules/users/ui/users_screen.dart';
import 'package:obwod/modules/sync/ui/change_words.dart';
import 'package:obwod/modules/sync/ui/history_screen.dart';
import 'package:obwod/modules/sync/ui/login_form.dart';
import 'package:obwod/modules/sync/ui/review_cards.dart';
import 'package:obwod/modules/updates/ui/update_screen.dart';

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
        final checks = [
          for (final c in conflicts)
            if (c.field.isNotEmpty) c,
        ];
        final aside = [
          for (final c in conflicts)
            if (c.field.isEmpty) c,
        ];
        final clock = sync.clockWarning();
        void reload() {
          setState(() {});
          widget.app.revision.value++;
        }

        final account = <Widget>[
          _StatusCard(widget.app, conflicts.length),
          if (clock != null)
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: const Text('Zły zegar'),
                subtitle: Text(clock),
              ),
            ),
          if (checks.isNotEmpty) ...[
            _Heading('Sprawdź: zmienione na dwóch (${checks.length})'),
            for (final c in checks.take(20))
              CheckCard(widget.app, c, done: reload),
          ],
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Historia zmian'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => HistoryScreen(widget.app),
              ),
            ),
          ),
          if (!sync.loggedIn) ...[
            const Text(
              'Konta pracowników zakłada właściciel w programie. Po zalogowaniu '
              'dane z tego urządzenia zostaną wysłane na serwer.',
            ),
            LoginForm(widget.app),
          ] else ...[
            const _Heading('Konto'),
            ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(sync.email),
              subtitle: Text(
                '${sync.server}\nRola: ${roleNames[sync.role] ?? sync.role}',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.devices),
              title: const Text('Urządzenia i hasło'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => DevicesScreen(widget.app),
                ),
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
              subtitle: const Text('Po każdej zmianie i co minutę'),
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
            TextButton(
              onPressed: () => setState(sync.logout),
              child: const Text('Wyloguj (dane zostają na urządzeniu)'),
            ),
          ],
        ];
        final rest = <Widget>[
          const _Heading('Urządzenia i serwer'),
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
          // token Proxmoxa daje władzę nad serwerem: tylko właściciel
          if (!sync.loggedIn || sync.role == 'owner')
            ListTile(
              leading: const Icon(Icons.settings_suggest_outlined),
              title: const Text('Serwer i Proxmox'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ManageServerScreen(widget.app),
                ),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add_circle_outline),
            title: const Text('Nowy serwer'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => NewServerScreen(widget.app),
                ),
              );
              if (mounted) setState(() {});
            },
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
          ListTile(
            leading: const Icon(Icons.system_update_alt),
            title: const Text('Wersja i aktualizacje'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => UpdateScreen(widget.app)),
            ),
          ),
          const _Heading('Kopie na tym urządzeniu'),
          BackupPanel(widget.app),
          if (aside.isNotEmpty) ...[
            const _Heading('Odłożone wersje z tego urządzenia'),
            for (final c in aside)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${kindNames[c.kind]}: ${c.title}'),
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
                        sync.restore(c);
                        reload();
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
        ];
        if (isWide(context)) return Columns([account, rest]);
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [...account, ...rest],
        );
      },
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// Jednym spojrzeniem: czy dane są na serwerze.
class _StatusCard extends StatelessWidget {
  const _StatusCard(this.app, this.conflicts);
  final AppData app;
  final int conflicts;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sync = app.sync;
    final status = app.syncStatus.value;
    final busy = status == 'Synchronizacja…';
    final (icon, title, color) = !sync.loggedIn
        ? (Icons.cloud_off, 'Praca na lokalnej kopii', colors.tertiaryContainer)
        : busy
        ? (Icons.sync, 'Synchronizuję…', colors.surfaceContainerHigh)
        : app.syncProblem
        ? (Icons.cloud_off, 'Brak synchronizacji', colors.errorContainer)
        : conflicts > 0 || app.heldDeletes > 0
        ? (Icons.warning_amber, 'Wymaga uwagi', colors.errorContainer)
        : (Icons.cloud_done_outlined, 'Połączono', colors.primaryContainer);
    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 48),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (sync.loggedIn && !busy) ...[
              const SizedBox(height: 4),
              Text('Czeka na wysłanie: ${sync.waitingCount}'),
            ],
            if (status.isNotEmpty && !busy) ...[
              const SizedBox(height: 4),
              Text(status, textAlign: TextAlign.center),
            ],
            if (busy) ...const [
              SizedBox(height: 14),
              LinearProgressIndicator(),
            ],
            if (sync.loggedIn) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: busy ? null : () => app.syncNow(),
                icon: const Icon(Icons.sync),
                label: const Text('Synchronizuj teraz'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
