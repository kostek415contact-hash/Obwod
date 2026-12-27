import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/app.dart';
import '../../core/files.dart';
import 'settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen(this.app, {super.key});
  final AppData app;

  Future<void> backup(BuildContext context) async {
    final d = DateTime.now();
    final name =
        'obwod-kopia-${d.year}-${d.month}-${d.day}-${d.hour}${d.minute.toString().padLeft(2, '0')}.db';
    final copy = File(p.join(app.directory, name));
    if (copy.existsSync()) copy.deleteSync();
    app.db.execute('VACUUM INTO ?', [copy.path]);
    final bytes = await copy.readAsBytes();
    copy.deleteSync();
    if (context.mounted) {
      await deliverFile(context, name, bytes, 'application/octet-stream');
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
        OutlinedButton.icon(
          onPressed: () => backup(context),
          icon: const Icon(Icons.save_alt),
          label: const Text('Zrób kopię zapasową bazy'),
        ),
        const SizedBox(height: 8),
        const Text(
          'Ta wersja nie ma synchronizacji: dane są tylko na tym urządzeniu.',
        ),
        const SizedBox(height: 16),
        const Text('Obwód 0.1.0'),
      ],
    ),
  );
}
