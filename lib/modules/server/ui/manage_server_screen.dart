import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/modules/server/data/proxmox.dart';
import 'package:obwod/modules/server/data/server_status.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/server/ui/proxmox_cards.dart';

/// Serwer, z którym synchronizuje program, i jego kontener na Proxmoksie.
class ManageServerScreen extends StatefulWidget {
  const ManageServerScreen(this.app, {super.key, this.openPve});
  final AppData app;
  final Proxmox Function(PveConfig)? openPve;

  @override
  State<ManageServerScreen> createState() => _ManageServerScreenState();
}

class _ManageServerScreenState extends State<ManageServerScreen> {
  /// Null: jeszcze nie sprawdzone.
  bool? alive;
  ServerStatus? status;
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
    } catch (e) {
      // odpowiedź z błędem też znaczy, że serwer stoi
      alive = alive == true || e is ApiException;
      error = describeError(e);
    }
    if (mounted) setState(() {});
  }

  Future<void> backup() async {
    try {
      await askForBackup(widget.app.sync.api);
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sync = widget.app.sync;
    final s = status;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.right)),
        ],
      ),
    );
    final server = <Widget>[
      if (!sync.loggedIn)
        const Text('Zaloguj się, żeby zobaczyć stan serwera.')
      else
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(switch (alive) {
                  true => 'Serwer działa',
                  false => 'Serwer nie odpowiada',
                  null => 'Sprawdzam…',
                }, style: theme.textTheme.titleMedium),
                Text(
                  '${sync.server}'
                  '${s == null || s.version.isEmpty ? '' : ' · PocketBase ${s.version}'}',
                ),
                if (error.isNotEmpty)
                  Text(error, style: TextStyle(color: theme.colorScheme.error)),
                TextButton(
                  onPressed: refresh,
                  child: const Text('Sprawdź jeszcze raz'),
                ),
              ],
            ),
          ),
        ),
      if (s != null && s.updated.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Dane i kopie', style: theme.textTheme.titleMedium),
                row('Baza danych', bytesWords(s.dataBytes)),
                row('Zdjęcia i załączniki', bytesWords(s.filesBytes)),
                row('Ostatnia kopia', s.backup),
                row('Druga kopia', s.second),
                row('Próba przywrócenia', s.restore),
                row('Stan z', s.updated),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: s.requested ? null : backup,
                  child: Text(
                    s.requested ? 'Kopia zamówiona (do minuty)' : 'Kopia teraz',
                  ),
                ),
              ],
            ),
          ),
        )
      // serwer na tym komputerze ma kopie w swoim oknie
      else if (sync.loggedIn &&
          sync.role == 'owner' &&
          alive == true &&
          !sync.server.contains('127.0.0.1'))
        const Text(
          'Żeby widzieć tu rozmiar danych i kopie, uruchom jeszcze raz '
          'serwer-kopie.sh w kontenerze (instrukcja: docs/SERWER.md).',
        ),
    ];
    final proxmox = [ProxmoxCards(widget.app, open: widget.openPve)];
    return Scaffold(
      appBar: AppBar(title: const Text('Serwer i Proxmox')),
      body: isWide(context)
          ? Columns([server, proxmox])
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [...server, const SizedBox(height: 12), ...proxmox],
            ),
    );
  }
}
