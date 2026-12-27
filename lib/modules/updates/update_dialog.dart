import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/app.dart';
import '../../core/widgets.dart';
import 'updater.dart';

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
    // kopia bazy przed aktualizacją
    final backup = File(p.join(app.directory, 'przed-aktualizacja.db'));
    if (backup.existsSync()) backup.deleteSync();
    app.db.execute('VACUUM INTO ?', [backup.path]);
    say('Pobieranie…');
    await installUpdate(update);
  } catch (e) {
    if (accepted) say('Nie udało się zaktualizować: $e');
  }
}
