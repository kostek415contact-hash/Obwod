import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/settings/ui/auto_update_switch.dart';
import 'package:obwod/modules/updates/data/updater.dart';
import 'package:obwod/modules/updates/ui/update_dialog.dart';
import 'package:obwod/modules/updates/ui/update_views.dart';

/// Jaka wersja działa, czy jest nowsza i instalacja jednym przyciskiem.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen(this.app, {this.find = findUpdate, super.key});
  final AppData app;

  /// Podmieniane w testach, żeby nie pytać GitHuba.
  final Future<Update?> Function() find;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Aktualizacje')),
    body: Narrow(
      width: 560,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          UpdateCard(app, find: find),
          AutoUpdateSwitch(app),
        ],
      ),
    ),
  );
}

/// Wersja programu, lista zmian nowszej i instalacja.
class UpdateCard extends StatefulWidget {
  const UpdateCard(
    this.app, {
    this.find = findUpdate,
    this.notes = releaseNotes,
    super.key,
  });
  final AppData app;
  final Future<Update?> Function() find;
  final Future<List<String>> Function(String version) notes;

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  Update? update;
  List<String> changes = const [];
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
      if (found != null) {
        widget.notes(found.version).then((n) {
          if (mounted) setState(() => changes = n);
        });
      }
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
    final found = error == null && !busy ? update : null;
    final (title, about) = busy
        ? ('Sprawdzam…', 'Łączę się z GitHubem.')
        : error != null
        ? ('Nie udało się', error!)
        : found != null
        ? (
            'Jest wersja ${found.version}',
            'Przed instalacją program zapisze kopię danych.',
          )
        : ('Masz najnowszą wersję', 'Nie ma nic do pobrania.');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            UpdateHeader(
              title,
              from: appVersion,
              to: found?.version,
              about: about,
              failed: error != null && !busy,
            ),
            if (found != null) ChangeList(changes),
            const SizedBox(height: 14),
            if (busy)
              const LinearProgressIndicator()
            else ...[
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
    );
  }
}
