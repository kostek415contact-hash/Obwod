import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/app.dart';
import '../../core/database.dart';
import '../../core/files.dart';
import '../../core/version.dart';
import '../../core/widgets.dart';
import '../databases/databases_screen.dart';
import '../protocols/files_section.dart';
import '../sync/sync_screen.dart';
import '../updates/update_dialog.dart';
import 'settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen(this.app, {super.key});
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
    }
  }

  Future<void> restore(BuildContext context) async {
    final automatic = app.sync.backupFiles();
    final picked = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Przywróć kopię'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, ''),
            child: const Text('Wybierz plik…'),
          ),
          for (final f in automatic)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, f.path),
              child: Text(
                'Automatyczna: ${p.basenameWithoutExtension(f.path)}',
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    final path = picked.isEmpty ? (await openFile())?.path : picked;
    if (path == null || !context.mounted) return;
    if (!await confirm(
      context,
      'Zastąpić dane na tym urządzeniu zawartością kopii? Obecny stan '
      'zostanie zapisany obok bazy jako przed-przywroceniem.db.',
    )) {
      return;
    }
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      restoreDatabase(app.db, path, app.directory);
      app.theme.value =
          ThemeMode.values.asNameMap()[app.settings.get('theme')] ??
          ThemeMode.system;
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ustawienia')),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Dane firmy na wycenie'),
        for (final f in SettingsRepo.fields.entries)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextFormField(
              initialValue: app.settings.get(f.key),
              decoration: InputDecoration(
                labelText: f.value,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => app.settings.set(f.key, v.trim()),
            ),
          ),
        const SizedBox(height: 24),
        ProtocolFilesSection(app),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => backup(context),
          icon: const Icon(Icons.save_alt),
          label: const Text('Zrób kopię zapasową bazy'),
        ),
        const Text('Kopia nie zawiera zdjęć: kopię zdjęć daje serwer.'),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => restore(context),
          icon: const Icon(Icons.restore),
          label: const Text('Przywróć kopię'),
        ),
        const SizedBox(height: 8),
        if (app.databases case final databases?)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.storage_outlined),
            title: const Text('Bazy danych'),
            subtitle: Text('włączona: ${databases.active.name}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => DatabasesScreen(databases),
              ),
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.sync),
          title: const Text('Synchronizacja z serwerem'),
          subtitle: Text(app.sync.loggedIn ? app.sync.email : 'niezalogowany'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => SyncScreen(app)),
          ),
        ),
        const SizedBox(height: 16),
        const Divider(height: 32),
        const Text('Wygląd'),
        const SizedBox(height: 8),
        ValueListenableBuilder(
          valueListenable: app.theme,
          builder: (_, mode, _) => SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('System')),
              ButtonSegment(value: ThemeMode.light, label: Text('Jasny')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Ciemny')),
            ],
            selected: {mode},
            onSelectionChanged: (s) => app.setTheme(s.first),
          ),
        ),
        const Divider(height: 32),
        _AutoUpdateSwitch(app),
        OutlinedButton.icon(
          onPressed: () => checkForUpdate(context, app, manual: true),
          icon: const Icon(Icons.system_update_alt),
          label: const Text('Sprawdź aktualizacje'),
        ),
        const SizedBox(height: 16),
        const Text('Obwód $appVersion'),
      ],
    ),
  );
}

class _AutoUpdateSwitch extends StatefulWidget {
  const _AutoUpdateSwitch(this.app);
  final AppData app;
  @override
  State<_AutoUpdateSwitch> createState() => _AutoUpdateSwitchState();
}

class _AutoUpdateSwitchState extends State<_AutoUpdateSwitch> {
  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Sprawdzaj aktualizacje przy starcie'),
    value: widget.app.settings.get('autoUpdate') != '0',
    onChanged: (v) =>
        setState(() => widget.app.settings.set('autoUpdate', v ? '1' : '0')),
  );
}
