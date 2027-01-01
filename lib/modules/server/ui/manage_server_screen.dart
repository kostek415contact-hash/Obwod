import 'package:flutter/material.dart';

import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/data/proxmox.dart';
import 'package:obwod/modules/server/data/server_status.dart';
import 'package:obwod/modules/server/ui/new_server_screen.dart';
import 'package:obwod/modules/server/ui/proxmox_cards.dart';
import 'package:obwod/modules/server/ui/server_screen.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:obwod/modules/users/ui/users_screen.dart';

/// Serwer, z którym synchronizuje program, i jego kontener na Proxmoksie.
class ManageServerScreen extends StatefulWidget {
  const ManageServerScreen(
    this.app, {
    super.key,
    this.openPve,
    this.proxmox = false,
  });
  final AppData app;
  final Proxmox Function(PveConfig)? openPve;

  /// Na telefonie: zakładka Proxmox zamiast serwera.
  final bool proxmox;

  @override
  State<ManageServerScreen> createState() => _ManageServerScreenState();
}

class _ManageServerScreenState extends State<ManageServerScreen> {
  /// Null: jeszcze nie sprawdzone.
  bool? alive;
  ServerStatus? status;
  List<User> people = const [];
  String error = '';

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final sync = widget.app.sync;
    if (!sync.loggedIn) return;
    setState(() {
      error = '';
      alive = null;
    });
    try {
      await sync.api.call('GET', '/api/health');
      alive = true;
      status = await serverStatus(sync.api);
      if (sync.role == 'owner') people = await UserRepo(sync.api).all();
    } catch (e) {
      // odpowiedź z błędem też znaczy, że serwer stoi
      alive = alive == true || e is ApiException;
      error = describeError(e);
    }
    if (mounted) setState(() {});
  }

  Future<void> restart() async {
    if (!await confirm(
      context,
      'Uruchomić serwer ponownie? Przez chwilę nikt nie zsynchronizuje.',
    )) {
      return;
    }
    try {
      await askServer(widget.app.sync.api, 'restart');
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    }
  }

  Future<void> open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) await refresh();
  }

  String since(DateTime time) {
    final d = DateTime.now().difference(time);
    return d.inDays > 0
        ? 'od ${d.inDays} dni'
        : d.inHours > 0
        ? 'od ${d.inHours} godz.'
        : 'od ${d.inMinutes} min';
  }

  List<Widget> serverCards(BuildContext context) {
    final theme = Theme.of(context);
    final sync = widget.app.sync;
    final s = status;
    if (!sync.loggedIn) {
      return [
        const NetCard('Serwer', [
          Text('Zaloguj się, żeby zobaczyć stan serwera.'),
        ]),
      ];
    }
    return [
      NetCard(
        switch (alive) {
          true => 'Serwer działa',
          false => 'Serwer nie odpowiada',
          null => 'Sprawdzam…',
        },
        [
          if (s?.runningSince case final t?) Text(since(t)),
          Text(
            '${sync.server}'
            '${s == null || s.version.isEmpty ? '' : ' · PocketBase ${s.version}'}',
          ),
          if (error.isNotEmpty)
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: refresh,
                child: const Text('Sprawdź jeszcze raz'),
              ),
              if (s != null && s.actions)
                TextButton(
                  onPressed: s.requested ? null : restart,
                  child: const Text('Uruchom ponownie'),
                ),
            ],
          ),
        ],
      ),
      if (s != null && s.updated.isNotEmpty)
        NetCard('Dane', [
          NetRow('Baza danych', bytesWords(s.dataBytes)),
          NetRow('Zdjęcia i załączniki', bytesWords(s.filesBytes)),
          if (s.diskTotal > 0)
            NetRow(
              'Dysk',
              '${bytesWords(s.diskUsed)} z ${bytesWords(s.diskTotal)}',
            ),
          NetRow('Ostatnia kopia', lastBackupWords(s)),
          NetRow('Stan z', s.updated),
        ])
      // serwer na tym komputerze ma kopie w swoim oknie
      else if (sync.role == 'owner' &&
          alive == true &&
          !sync.server.contains('127.0.0.1'))
        const NetCard('Dane', [
          Text(
            'Żeby widzieć tu rozmiar danych i kopie, uruchom jeszcze raz '
            'serwer-kopie.sh w kontenerze (instrukcja: docs/SERWER.md).',
          ),
        ]),
      if (sync.role == 'owner')
        NetCard('Konta', [
          for (final u in people) NetRow(u.title, roleNames[u.role] ?? u.role),
          OutlinedButton(
            onPressed: () => open(
              LiveView(widget.app.revision, () => UsersScreen(widget.app)),
            ),
            child: const Text('Dodaj pracownika'),
          ),
        ]),
      if (s != null && s.actions)
        NetCard('Dziennik błędów', [
          if (s.log.isEmpty)
            const Text('Bez błędów.')
          else
            SelectableText(
              s.log,
              maxLines: 12,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            ),
        ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final links = <Widget>[
      OutlinedButton(
        onPressed: () => open(NewServerScreen(widget.app)),
        child: const Text('Postaw nowy serwer'),
      ),
      if (canRunServer)
        OutlinedButton(
          onPressed: () => open(ServerScreen(widget.app)),
          child: const Text('Serwer na tym komputerze'),
        ),
    ];
    final bottom = Padding(
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: links,
      ),
    );
    final proxmox = <Widget>[ProxmoxCards(widget.app, open: widget.openPve)];
    final showPve = widget.proxmox;
    return NetFrame(
      widget.app,
      tab: showPve ? NetTab.proxmox : NetTab.server,
      title: wide ? 'Serwer i Proxmox' : (showPve ? 'Proxmox' : 'Serwer'),
      body: netColumns(context, [
        if (wide || !showPve) [...serverCards(context), if (!wide) bottom],
        if (wide || showPve) [...proxmox, if (wide) bottom],
      ]),
    );
  }
}
