import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/settings/ui/auto_update_switch.dart';
import 'package:obwod/modules/updates/data/updater.dart';
import 'package:obwod/modules/updates/ui/update_dialog.dart';

/// Jaka wersja działa, czy jest nowsza i instalacja jednym przyciskiem.
class UpdateScreen extends StatefulWidget {
  const UpdateScreen(this.app, {this.find = findUpdate, super.key});
  final AppData app;

  /// Podmieniane w testach, żeby nie pytać GitHuba.
  final Future<Update?> Function() find;

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  Update? update;
  String? error;
  bool busy = true;

  @override
  void initState() {
    super.initState();
    check();
  }

  Future<void> check() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final found = await widget.find();
      if (mounted) setState(() => update = found);
    } catch (e) {
      if (mounted) setState(() => error = describeUpdateError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> install() async {
    setState(() => busy = true);
    try {
      await installWithBackup(context, widget.app, update!);
    } catch (e) {
      if (mounted) setState(() => error = describeUpdateError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (icon, title, about) = busy
        ? (Icons.hourglass_top, 'Sprawdzam…', 'Łączę się z GitHubem.')
        : error != null
        ? (Icons.cloud_off, 'Nie udało się', error!)
        : update != null
        ? (
            Icons.new_releases_outlined,
            'Jest wersja ${update!.version}',
            'Przed instalacją program zapisze kopię danych.',
          )
        : (
            Icons.check_circle_outline,
            'Masz najnowszą wersję',
            'Nie ma nic do pobrania.',
          );
    return Scaffold(
      appBar: AppBar(title: const Text('Aktualizacje')),
      body: Narrow(
        width: 560,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              color: update != null && error == null
                  ? colors.primaryContainer
                  : null,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(icon, size: 48),
                    const SizedBox(height: 10),
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(about, textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    const Text('Zainstalowana: $appVersion'),
                    if (busy) ...const [
                      SizedBox(height: 14),
                      LinearProgressIndicator(),
                    ] else ...[
                      const SizedBox(height: 14),
                      if (update != null)
                        FilledButton.icon(
                          onPressed: install,
                          icon: const Icon(Icons.download),
                          label: const Text('Pobierz i zainstaluj'),
                        ),
                      TextButton(
                        onPressed: check,
                        child: const Text('Sprawdź ponownie'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            AutoUpdateSwitch(widget.app),
          ],
        ),
      ),
    );
  }
}
