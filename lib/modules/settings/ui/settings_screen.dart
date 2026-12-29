import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/settings/ui/look_screen.dart';
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/updates/ui/update_screen.dart';
import 'package:obwod/modules/settings/ui/company_form.dart';
import 'package:obwod/modules/settings/ui/backup_panel.dart';
import 'package:obwod/modules/lock/ui/lock_panel.dart';
import 'package:obwod/modules/settings/ui/licenses.dart';

/// Na komputerze karty w dwóch kolumnach, na telefonie krótka lista.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen(this.app, {super.key});
  final AppData app;

  Widget programPanel(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => UpdateScreen(app)),
        ),
        icon: const Icon(Icons.system_update_alt),
        label: const Text('Aktualizacje'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => showLicenses(context),
        icon: const Icon(Icons.gavel),
        label: const Text('Licencje'),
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
                'Zabezpieczenia',
                'PIN i odcisk palca',
                (_) => LockPanel(app),
              ),
              entry(
                context,
                'Kopia zapasowa',
                'zapis i przywracanie',
                (_) => BackupPanel(app),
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
                    section('Zabezpieczenia', LockPanel(app)),
                    section('Program', programPanel(context)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    section('Wygląd', LookPanel(app)),
                    section('Kopia zapasowa', BackupPanel(app)),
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
