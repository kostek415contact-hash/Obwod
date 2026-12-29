import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/updates/data/updater.dart';

/// Przy starcie błędy (np. brak internetu) są pomijane po cichu.
Future<void> checkForUpdate(
  BuildContext context,
  AppData app, {
  bool manual = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  var accepted = manual;
  try {
    final update = await findUpdate();
    if (!context.mounted) return;
    if (update == null) {
      if (manual) say('Brak nowszej wersji.');
      return;
    }
    if (!await confirm(
      context,
      'Jest nowa wersja ${update.version}. Pobrać i zainstalować?',
    )) {
      return;
    }
    accepted = true;
    await installWithBackup(context, app, update);
  } catch (e) {
    if (accepted) say('Nie udało się zaktualizować: ${describeUpdateError(e)}');
  }
}

/// Kopia baz, a potem pobranie i instalacja z oknem postępu.
Future<void> installWithBackup(
  BuildContext context,
  AppData app,
  Update update,
) async {
  // kopia przed aktualizacją, każdej bazy: nowa wersja zmienia je wszystkie
  final databases = app.databases;
  for (final one in [
    app,
    for (final e in databases?.list ?? [])
      if (e.id != databases!.activeId) databases.open(e.id),
  ]) {
    final backup = File(p.join(one.directory, 'przed-aktualizacja.db'));
    if (backup.existsSync()) backup.deleteSync();
    one.db.execute('VACUUM INTO ?', [backup.path]);
  }
  if (!context.mounted) return;
  final progress = ValueNotifier(const Progress('Przygotowanie…'));
  final navigator = Navigator.of(context, rootNavigator: true);
  final window = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ProgressDialog(update.version, progress),
  );
  navigator.push(window);
  try {
    await installUpdate(update, (p) => progress.value = p);
  } finally {
    if (window.isActive) navigator.removeRoute(window);
  }
}

class ProgressDialog extends StatelessWidget {
  const ProgressDialog(this.version, this.progress, {super.key});
  final String version;
  final ValueNotifier<Progress> progress;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: AlertDialog(
      title: Text('Aktualizacja do $version'),
      content: ValueListenableBuilder(
        valueListenable: progress,
        builder: (_, p, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.label),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: p.done),
          ],
        ),
      ),
    ),
  );
}
