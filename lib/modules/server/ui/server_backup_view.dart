import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/core/ui/ask_fields.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/data/server_backup.dart';

/// Kopie danych serwera na tym komputerze.
class ServerBackupView extends StatefulWidget {
  const ServerBackupView(this.server, {super.key, this.onChanged});
  final LocalServer server;

  /// Po przywróceniu serwer jest zatrzymywany i uruchamiany od nowa.
  final VoidCallback? onChanged;

  @override
  State<ServerBackupView> createState() => _ServerBackupViewState();
}

class _ServerBackupViewState extends State<ServerBackupView> {
  late final backups = ServerBackups(widget.server.directory);
  bool busy = false;
  String error = '';

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
    } catch (e) {
      error = describeError(e);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> chooseSecond() async {
    final values = await askFields(context, 'Druga kopia', {
      'Katalog na innym dysku (puste = wyłącz)': backups.second,
    });
    if (values != null && mounted) {
      setState(() => backups.second = values.first);
    }
  }

  Future<void> restore() async {
    final files = <String, String>{
      for (final f in backups.files) p.basename(f.path): f.path,
    };
    if (files.isEmpty) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Przywróć kopię serwera'),
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Obecne dane serwera zostaną odłożone obok, nie skasowane.',
            ),
          ),
          for (final name in files.keys)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, files[name]),
              child: Text(name),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await run(() async {
      final wasRunning = await widget.server.running();
      if (wasRunning) await widget.server.stop();
      final file = backups.files.firstWhere((f) => f.path == picked);
      await backups.restore(file);
      if (wasRunning) await widget.server.start();
      widget.onChanged?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = backups.state;
    final can = !busy && backups.hasData;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Text('Kopie danych', style: Theme.of(context).textTheme.titleMedium),
        const Text(
          'Raz dziennie, gdy program jest otwarty. Zostaje 7 dziennych, '
          '4 tygodniowe i 3 miesięczne. Raz w tygodniu program sprawdza, czy '
          'kopię da się otworzyć.',
        ),
        const SizedBox(height: 8),
        Text('Ostatnia: ${state['kopia'] ?? 'jeszcze nie było'}'),
        Text(
          'Druga: ${backups.second.isEmpty ? 'nieustawiona' : state['druga'] ?? backups.second}',
        ),
        Text('Sprawdzenie: ${state['proba'] ?? 'jeszcze nie było'}'),
        if (error.isNotEmpty)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: can ? () => run(backups.run) : null,
              child: Text(busy ? 'Chwileczkę…' : 'Zrób kopię teraz'),
            ),
            OutlinedButton(
              onPressed: busy ? null : chooseSecond,
              child: const Text('Druga kopia…'),
            ),
            OutlinedButton(
              onPressed: busy || backups.files.isEmpty ? null : restore,
              child: const Text('Przywróć…'),
            ),
          ],
        ),
      ],
    );
  }
}
