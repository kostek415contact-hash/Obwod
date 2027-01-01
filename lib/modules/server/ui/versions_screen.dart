import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/data/server_status.dart';
import 'package:obwod/modules/server/ui/new_server_screen.dart';
import 'package:obwod/modules/server/ui/wipe_card.dart';
import 'package:obwod/modules/settings/ui/auto_update_switch.dart';
import 'package:obwod/modules/settings/ui/backup_panel.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';
import 'package:obwod/modules/updates/data/updater.dart';
import 'package:obwod/modules/updates/ui/update_screen.dart';

/// Stawia serwer testowy obok głównego, z plikami z gałęzi test.
const testServerCommand =
    'curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/'
    'Obwod/test/tools/serwer.sh | sh -s test';

/// Wersje programu i serwera oraz kopie zapasowe.
class VersionsScreen extends StatefulWidget {
  const VersionsScreen(this.app, {super.key, this.find = findUpdate});
  final AppData app;
  final Future<Update?> Function() find;

  @override
  State<VersionsScreen> createState() => _VersionsScreenState();
}

class _VersionsScreenState extends State<VersionsScreen> {
  ServerStatus? status;
  String error = '';

  bool get owner => widget.app.sync.loggedIn && widget.app.sync.role == 'owner';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!owner) return;
    try {
      final found = await serverStatus(widget.app.sync.api);
      if (mounted) {
        setState(() {
          status = found;
          error = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    }
  }

  Future<void> send(Future<void> Function(Api api) action) async {
    try {
      await action(widget.app.sync.api);
      await load();
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    }
  }

  /// Prośba o czynność po potwierdzeniu.
  Future<void> ask(String question, String action, [String arg = '']) async {
    if (question.isNotEmpty && !await confirm(context, question)) return;
    await send((api) => askServer(api, action, arg));
  }

  bool newerPocketBase(ServerStatus s) =>
      s.version.isNotEmpty && compareVersions(s.version, pocketbaseVersion) < 0;

  Future<void> update(ServerStatus s) => ask(
    'Zaktualizować serwer? Przez chwilę nikt nie zsynchronizuje.',
    'aktualizuj',
    newerPocketBase(s) ? pocketbaseVersion : '',
  );

  Future<void> settings(ServerStatus s) async {
    var hour = s.hour, daily = s.keepDaily, weekly = s.keepWeekly;
    var monthly = s.keepMonthly, night = s.night;
    Widget pick(
      String label,
      int value,
      List<int> choices,
      ValueChanged<int> set,
    ) => DropdownButtonFormField<int>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final n in {...choices, value}.toList()..sort())
          DropdownMenuItem(value: n, child: Text('$n')),
      ],
      onChanged: (v) => set(v!),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: const Text('Kopie i poprawki'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                pick('Godzina kopii (i 30 minut)', hour, [
                  for (var h = 0; h < 24; h++) h,
                ], (v) => hour = v),
                pick('Trzymaj dziennych', daily, [
                  3,
                  7,
                  14,
                  30,
                ], (v) => daily = v),
                pick('Tygodniowych', weekly, [2, 4, 8], (v) => weekly = v),
                pick('Miesięcznych', monthly, [3, 6, 12], (v) => monthly = v),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Poprawki systemu w nocy'),
                  value: night,
                  onChanged: (v) => set(() => night = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Zapisz'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await send(
      (api) => saveBackupSettings(
        api,
        hour: hour,
        daily: daily,
        weekly: weekly,
        monthly: monthly,
        night: night,
      ),
    );
  }

  Future<void> restore(ServerStatus s) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Którą kopię przywrócić?'),
        children: [
          for (final b in s.backups)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, b),
              child: Text(backupWords(b)),
            ),
        ],
      ),
    );
    if (name == null || !mounted) return;
    if (!await confirm(
          context,
          'Przywrócić serwer z kopii ${backupWords(name)}? Konta i dane wrócą '
          'do tamtego dnia. Obecne dane zostaną odłożone na serwerze.',
        ) ||
        !mounted) {
      return;
    }
    await ask(
      'Na pewno? Urządzenia dosyłają potem tylko to, co same mają.',
      'przywroc',
      name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = <Widget>[
      NetCard('Aplikacja', [
        UpdateCard(widget.app, find: widget.find),
        AutoUpdateSwitch(widget.app),
      ]),
      NetCard('Kopie na tym urządzeniu', [BackupPanel(widget.app)]),
    ];
    final s = status;
    // bez konta czyścimy to urządzenie; pracownik nie może nic
    if (!widget.app.sync.loggedIn) app.add(WipeCard(widget.app));
    final busy = s != null && (s.requested || s.action.isNotEmpty);
    void Function()? when(VoidCallback f) => busy ? null : f;
    final server = <Widget>[];
    final copies = <Widget>[];
    // bazy testowej nie pilnuje skrypt serwisowy, więc prośby by wisiały
    final testBase = Uri.tryParse(widget.app.sync.server)?.port == 8091;
    if (owner && testBase) {
      // bez skryptu prośby z bazy testowej wisiałyby bez końca
      final ready = s != null && s.diskTotal > 0;
      server.add(
        NetCard('Serwer testowy', [
          Text(
            ready
                ? 'Pliki serwera z gałęzi test. Aktualizacje systemu i kopie '
                      'obsługuje się po przełączeniu na bazę główną.'
                : 'Żeby czyścić dane testowe i sprawdzać nowości serwera, '
                      'uruchom raz w kontenerze:',
          ),
          if (!ready) const CommandBox(testServerCommand),
        ]),
      );
    }
    if (owner) {
      if (!testBase)
        server.add(
          NetCard('Serwer', [
            if (error.isNotEmpty)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (s == null || !s.actions)
              const Text(
                'Serwer nie ma jeszcze tej funkcji. W kontenerze uruchom jeszcze '
                'raz serwer-kopie.sh (docs/SERWER.md).',
              )
            else ...[
              NetRow(
                'PocketBase',
                newerPocketBase(s) ? '${s.version} · jest nowsza' : s.version,
              ),
              NetRow(
                'System Debian',
                s.systemUpdates == 0
                    ? 'aktualny'
                    : 'poprawki: ${s.systemUpdates}',
              ),
              NetRow('Stan z', s.updated),
              if (s.autoFiles case final on?)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pliki Obwodu same, co 10 minut'),
                  value: on,
                  onChanged: (v) =>
                      send((api) => setServerSwitch(api, 'auto_files', v)),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Poprawki systemu w nocy'),
                value: s.night,
                onChanged: (v) =>
                    send((api) => setServerSwitch(api, 'night', v)),
              ),
              if (busy)
                const Text('Serwer wykonuje prośbę. Zacznie w ciągu minuty.'),
              if (s.diskTotal == 0)
                const Text(
                  'Żeby aktualizować z programu, uruchom w kontenerze jeszcze raz '
                  'serwer-kopie.sh (docs/SERWER.md).',
                )
              else ...[
                FilledButton(
                  onPressed: when(() => update(s)),
                  child: const Text('Zaktualizuj serwer'),
                ),
                const Text(
                  'Najpierw robi kopię, potem pliki Obwodu, PocketBase i poprawki '
                  'systemu. Gdy PocketBase nie wstanie, wraca do poprzedniego.',
                ),
              ],
              Wrap(
                children: [
                  TextButton(
                    onPressed: when(() => ask('', 'stan')),
                    child: const Text('Sprawdź na serwerze'),
                  ),
                  TextButton(onPressed: load, child: const Text('Odśwież')),
                ],
              ),
            ],
          ]),
        );
      if (s != null && s.diskTotal > 0) {
        app.add(WipeCard(widget.app, sent: load, testBase: testBase));
      }
      if (s != null && s.actions && !testBase) {
        copies.add(
          NetCard('Kopie na serwerze', [
            NetRow(
              'Codziennie',
              '${s.hour}:30 · ${s.keepDaily} dni, ${s.keepWeekly} tyg., '
                  '${s.keepMonthly} mies.',
            ),
            NetRow('Ostatnia', lastBackupWords(s)),
            NetRow('Druga kopia', s.second),
            NetRow('Próba przywrócenia', s.restore),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: when(() => ask('', 'kopia')),
              child: const Text('Kopia teraz'),
            ),
            OutlinedButton(
              onPressed: when(() => ask('', 'sprawdz')),
              child: const Text('Sprawdź kopię'),
            ),
            OutlinedButton(
              onPressed: s.backups.isEmpty ? null : when(() => restore(s)),
              child: const Text('Przywróć…'),
            ),
            TextButton(
              onPressed: when(() => settings(s)),
              child: const Text('Ustawienia kopii i poprawek'),
            ),
          ]),
        );
        copies.add(
          const NetCard('Druga kopia poza serwerem', [
            Text(
              'Cel ustawia się w kontenerze: wymaga dopisania klucza na drugim '
              'komputerze, a program nie powinien móc sam wysłać danych gdzie '
              'indziej.',
            ),
            SizedBox(height: 8),
            CommandBox(
              'obwod-kopia druga uzytkownik@192.168.1.20:kopie-obwodu',
            ),
          ]),
        );
      }
    }
    // oba dzienniki zaczynają linie od daty, więc wystarczy posortować
    final history = [
      if (owner) ...?s?.history,
      ...appUpdates(widget.app.settings),
    ]..sort((a, b) => b.compareTo(a));
    if (history.isNotEmpty) {
      server.add(
        NetCard('Historia', [for (final h in history.take(10)) Text(h)]),
      );
    }
    // bez konta właściciela kopie idą do drugiej kolumny, żeby na komputerze
    // nic nie było rozciągnięte na całą szerokość
    if (!owner) {
      copies.addAll(app.skip(1));
      app.length = 1;
    }
    return NetFrame(
      widget.app,
      tab: NetTab.versions,
      title: 'Wersje i kopie',
      body: netColumns(context, [app, server, copies]),
    );
  }
}
