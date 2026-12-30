import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/sheets.dart';
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/updates/data/updater.dart';
import 'package:obwod/modules/updates/ui/update_views.dart';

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
    final notes = releaseNotes(update.version);
    if (!await askToUpdate(context, update.version, notes) ||
        !context.mounted) {
      return;
    }
    accepted = true;
    await installWithBackup(context, app, update);
  } catch (e) {
    if (accepted) say('Nie udało się zaktualizować: ${describeUpdateError(e)}');
  }
}

/// Okno przy starcie: co nowego i czy instalować teraz.
Future<bool> askToUpdate(
  BuildContext context,
  String version,
  Future<List<String>> notes,
) async =>
    await showSheet<bool>(
      context,
      (c) => SheetFrame(
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Później'),
          ),
          mainButton(c, 'Zaktualizuj', () => Navigator.pop(c, true)),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            UpdateHeader(
              'Nowa wersja Obwodu',
              from: appVersion,
              to: version,
              about: 'Przed instalacją program zapisze kopię danych.',
            ),
            FutureBuilder(
              future: notes,
              builder: (_, found) => ChangeList(found.data ?? const []),
            ),
          ],
        ),
      ),
    ) ??
    false;

/// Kopia baz, a potem pobranie i instalacja z oknem postępu.
Future<void> installWithBackup(
  BuildContext context,
  AppData app,
  Update update,
) async {
  final progress = ValueNotifier(
    const Progress('Zapisuję kopię danych…', null, 0),
  );
  final navigator = Navigator.of(context, rootNavigator: true);
  final window = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ProgressDialog(update.version, progress),
  );
  navigator.push(window);
  try {
    // okno ma się pokazać, zanim kopia dużej bazy na chwilę zajmie program
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _backup(app);
    await installUpdate(update, (p) => progress.value = p);
  } finally {
    if (window.isActive) navigator.removeRoute(window);
  }
}

/// Kopia przed aktualizacją, każdej bazy: nowa wersja zmienia je wszystkie.
void _backup(AppData app) {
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
}
