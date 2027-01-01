import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/core/util/dates.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/widgets.dart';

/// Zapis kopii bazy i przywracanie jej (także z kopii automatycznej).
class BackupPanel extends StatelessWidget {
  const BackupPanel(this.app, {super.key});
  final AppData app;

  Future<void> backup(BuildContext context) async {
    final d = DateTime.now();
    final name =
        'obwod-kopia-${d.year}-${d.month}-${d.day}-${d.hour}${d.minute.toString().padLeft(2, '0')}.db';
    final copy = File(p.join(app.directory, name));
    backupDatabase(app.db, copy.path);
    final bytes = await copy.readAsBytes();
    copy.deleteSync();
    if (context.mounted) {
      await deliverFile(context, name, bytes, 'application/octet-stream');
      app.settings.set('lastBackup', '${d.millisecondsSinceEpoch}');
      app.revision.value++;
    }
  }

  Future<void> restore(BuildContext context) async {
    final automatic = app.sync.backupFiles();
    final picked = await showSheet<String>(
      context,
      (c) => SheetFrame(
        title: 'Przywróć kopię',
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Anuluj'),
          ),
        ],
        child: Column(
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Wybierz plik…'),
                onTap: () => Navigator.pop(c, ''),
              ),
            ),
            for (final f in automatic)
              Card(
                child: ListTile(
                  title: Text(
                    'Automatyczna: ${p.basenameWithoutExtension(f.path)}',
                  ),
                  onTap: () => Navigator.pop(c, f.path),
                ),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final path = picked.isEmpty ? (await openFile())?.path : picked;
    if (path == null || !context.mounted) return;
    if (!await confirm(
      context,
      'Zastąpić dane na tym urządzeniu zawartością kopii? Obecny stan '
      'zostanie zapisany obok bazy jako przed-przywroceniem.db.'
      '${app.sync.loggedIn ? '\n\nJesteś połączony z serwerem: wpisy dodane po '
                'kopii wrócą z serwera, a różnice z kopii trafią do '
                '„Odłożonych wersji”.' : ''}',
    )) {
      return;
    }
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      restoreDatabase(app.db, path, app.directory);
      app.look.value = Look.decode(app.settings.get('theme'));
      app.revision.value++;
      messenger.showSnackBar(
        const SnackBar(content: Text('Przywrócono kopię.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Nie udało się przywrócić: ${e is FormatException ? e.message : e}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = int.tryParse(app.settings.get('lastBackup'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => backup(context),
              icon: const Icon(Icons.save_alt),
              label: const Text('Zrób kopię'),
            ),
            OutlinedButton.icon(
              onPressed: () => restore(context),
              icon: const Icon(Icons.restore),
              label: const Text('Przywróć kopię'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${last == null ? 'Nie było jeszcze kopii z tego urządzenia' : 'Ostatnia kopia: ${formatDay(last)}'}. '
          'Kopia nie zawiera zdjęć.',
        ),
      ],
    );
  }
}
