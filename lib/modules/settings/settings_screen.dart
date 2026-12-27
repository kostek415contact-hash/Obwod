import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/app.dart';
import '../../core/database.dart';
import '../../core/files.dart';
import '../clients/client_screen.dart' show formatDay;
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'look_screen.dart';
import '../../core/version.dart';
import '../../core/widgets.dart';
import '../updates/update_dialog.dart';
import 'settings.dart';

/// Na komputerze karty w dwóch kolumnach, na telefonie krótka lista.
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
      'zostanie zapisany obok bazy jako przed-przywroceniem.db.',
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

  Widget backupPanel(BuildContext context) {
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

  Widget programPanel(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _AutoUpdateSwitch(app),
      OutlinedButton.icon(
        onPressed: () => checkForUpdate(context, app, manual: true),
        icon: const Icon(Icons.system_update_alt),
        label: const Text('Sprawdź aktualizacje'),
      ),
      const SizedBox(height: 8),
      const Text('Obwód $appVersion'),
    ],
  );

  Widget section(String title, Widget child) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );

  Widget entry(
    BuildContext context,
    String title,
    String subtitle,
    Widget Function(BuildContext) child,
  ) => Card(
    child: ListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: Narrow(
              width: 560,
              child: ValueListenableBuilder(
                valueListenable: app.revision,
                builder: (c, _, _) => ListView(
                  padding: const EdgeInsets.all(12),
                  children: [child(c)],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ustawienia')),
    body: LayoutBuilder(
      builder: (context, size) {
        if (size.maxWidth < 760) {
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              entry(
                context,
                'Firma',
                'nazwa, NIP, kontakt, uwagi na wycenie',
                (_) => CompanyForm(app),
              ),
              entry(
                context,
                'Wygląd',
                'motyw, wielkość przycisków i tekstu',
                (_) => LookPanel(app),
              ),
              entry(
                context,
                'Kopia zapasowa',
                'zapis i przywracanie',
                backupPanel,
              ),
              entry(
                context,
                'Program',
                'Obwód $appVersion · aktualizacje',
                programPanel,
              ),
            ],
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    section('Firma', CompanyForm(app)),
                    section('Program', programPanel(context)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    section('Wygląd', LookPanel(app)),
                    section('Kopia zapasowa', backupPanel(context)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Dane firmy; zapisują się od razu podczas pisania.
class CompanyForm extends StatefulWidget {
  const CompanyForm(this.app, {super.key});
  final AppData app;
  @override
  State<CompanyForm> createState() => _CompanyFormState();
}

class _CompanyFormState extends State<CompanyForm> {
  bool saved = false;

  String? problem(String key, String value) {
    if (value.isEmpty) return null;
    if (key == 'nip' && value.replaceAll(RegExp(r'[\s-]'), '').length != 10) {
      return 'NIP ma 10 cyfr';
    }
    if (key == 'email' && !RegExp(r'^\S+@\S+\.\S+$').hasMatch(value)) {
      return 'To nie wygląda na adres e-mail';
    }
    return null;
  }

  Widget field(String key) {
    final value = widget.app.settings.get(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        initialValue: value,
        decoration: InputDecoration(
          labelText: SettingsRepo.fields[key],
          errorText: problem(key, value),
        ),
        onChanged: (v) => setState(() {
          widget.app.settings.set(key, v.trim());
          saved = true;
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          saved ? 'Zapisano ✓' : 'Te dane trafiają na PDF.',
          style: TextStyle(color: Palette.of(context).muted),
        ),
      ),
      field('company'),
      field('address'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: field('nip')),
          const SizedBox(width: 8),
          Expanded(child: field('phone')),
        ],
      ),
      field('email'),
      field('footer'),
    ],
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
