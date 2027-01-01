import 'dart:io';

import 'package:flutter/material.dart';

import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/lock/ui/lock_panel.dart';
import 'package:obwod/modules/sync/ui/change_words.dart';
import 'package:obwod/modules/sync/ui/history_screen.dart';
import 'package:obwod/modules/sync/ui/login_form.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';
import 'package:obwod/modules/sync/ui/review_cards.dart';
import 'package:obwod/modules/sync/ui/sync_cards.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:obwod/modules/users/ui/users_screen.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen(this.app, {super.key});
  final AppData app;
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  AppData get app => widget.app;

  void reload() {
    setState(() {});
    app.revision.value++;
  }

  Future<void> open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) setState(() {});
  }

  Widget link(IconData icon, String title, Widget Function() screen) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => open(screen()),
      );

  Widget toggle(String title, String key, {required bool on}) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    value: on ? app.settings.get(key) != '0' : app.settings.get(key) == '1',
    onChanged: (v) => setState(() => app.settings.set(key, v ? '1' : '0')),
  );

  @override
  Widget build(BuildContext context) => NetFrame(
    app,
    tab: NetTab.sync,
    title: 'Synchronizacja',
    body: ListenableBuilder(
      listenable: Listenable.merge([app.syncStatus, app.revision]),
      builder: (context, _) =>
          netColumns(context, [account(), devices(), changes()]),
    ),
  );

  List<Widget> account() {
    final sync = app.sync;
    return [
      _StatusCard(app, sync.conflicts().length),
      if (!sync.loggedIn)
        NetCard('Logowanie', [
          const Text(
            'Konta pracowników zakłada właściciel w programie. Po zalogowaniu '
            'dane z tego urządzenia zostaną wysłane na serwer.',
          ),
          LoginForm(app),
        ])
      else
        NetCard('Konto', [
          Text(sync.email),
          Text('${sync.server} · ${roleNames[sync.role] ?? sync.role}'),
          toggle('Synchronizuj na żywo', 'sync.auto', on: true),
          if (Platform.isAndroid)
            toggle('Zdjęcia tylko przez Wi-Fi', 'photos.wifiOnly', on: false),
          link(
            Icons.lock_outline,
            'Blokada: PIN lub odcisk palca',
            () => Scaffold(
              appBar: AppBar(title: const Text('Zabezpieczenia')),
              body: Narrow(
                width: 560,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [LockPanel(app)],
                ),
              ),
            ),
          ),
          if (sync.role == 'owner')
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.group),
              title: const Text('Pracownicy i uprawnienia'),
              subtitle: sync.managesUsers
                  ? null
                  : const Text(
                      'Serwer ma starszą wersję. Zaktualizuj go: obwod-update',
                    ),
              trailing: const Icon(Icons.chevron_right),
              enabled: sync.managesUsers,
              onTap: () => open(LiveView(app.revision, () => UsersScreen(app))),
            ),
          if (app.heldDeletes > 0) ...[
            Text(
              'Wstrzymane usunięcia: ${app.heldDeletes}. Dużo rekordów ma '
              'zostać usuniętych naraz.',
            ),
            TextButton(
              onPressed: () async {
                if (!await confirm(
                  context,
                  'Usunąć ${app.heldDeletes} rekordów na urządzeniu lub '
                  'serwerze?',
                )) {
                  return;
                }
                await app.syncNow(confirmDeletes: true);
              },
              child: const Text('Potwierdź'),
            ),
          ],
          TextButton(
            onPressed: () => setState(sync.logout),
            child: const Text('Wyloguj (dane zostają na urządzeniu)'),
          ),
        ]),
    ];
  }

  List<Widget> devices() {
    final sync = app.sync;
    final clock = sync.clockWarning();
    return [
      if (clock != null)
        NetCard('Zły zegar', [
          Text(clock),
        ], color: Theme.of(context).colorScheme.tertiaryContainer),
      if (sync.loggedIn) ...[DevicesCard(app), WhereCard(sync.server)],
    ];
  }

  List<Widget> changes() {
    final sync = app.sync;
    final conflicts = sync.conflicts();
    final checks = [
      for (final c in conflicts)
        if (c.field.isNotEmpty) c,
    ];
    final aside = [
      for (final c in conflicts)
        if (c.field.isEmpty) c,
    ];
    return [
      if (checks.isNotEmpty)
        NetCard('Sprawdź: zmienione na dwóch (${checks.length})', [
          for (final c in checks.take(20)) CheckCard(app, c, done: reload),
        ]),
      HistoryCard(app, open: () => open(HistoryScreen(app))),
      if (aside.isNotEmpty)
        NetCard('Odłożone wersje z tego urządzenia', [
          for (final c in aside)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${kindNames[c.kind]}: '
                '${c.title.isEmpty ? docName(app, c.doc.data) : c.title}',
              ),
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
          if (aside.length > 1)
            TextButton(
              onPressed: () async {
                if (!await confirm(
                  context,
                  'Odrzucić wszystkie odłożone wersje (${aside.length})? '
                  'Zostaje to, co jest teraz w programie.',
                )) {
                  return;
                }
                aside.forEach(sync.dismiss);
                reload();
              },
              child: const Text('Odrzuć wszystkie'),
            ),
        ]),
    ];
  }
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
        : sync.waitingCount == 0
        ? (
            Icons.cloud_done_outlined,
            'Wszystko zsynchronizowane',
            colors.primaryContainer,
          )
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
              Text('${lastSync(app)}Czeka na wysłanie: ${sync.waitingCount}'),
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

/// „Ostatnio 17:52 · ” albo nic.
String lastSync(AppData app) {
  final t = DateTime.tryParse(app.settings.get('sync.lastOk'));
  if (t == null) return '';
  String two(int n) => '$n'.padLeft(2, '0');
  final day = DateTime.now().difference(t).inHours < 20
      ? ''
      : '${two(t.day)}.${two(t.month)} ';
  return 'Ostatnio $day${two(t.hour)}:${two(t.minute)} · ';
}
