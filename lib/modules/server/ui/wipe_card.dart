import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/lock/data/app_lock.dart';
import 'package:obwod/modules/server/data/server_status.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/sync_base.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';

const wipeWord = 'WYCZYŚĆ';

/// Czyści wszystkie dane: właściciel na serwerze (urządzenia idą za nim), a bez
/// konta tylko to urządzenie. Zawsze po haśle i przepisaniu słowa.
class WipeCard extends StatelessWidget {
  const WipeCard(this.app, {this.sent, this.testBase = false, super.key});
  final AppData app;

  /// Program połączony z bazą testową: czyści tylko ją.
  final bool testBase;

  /// Po wysłaniu prośby do serwera.
  final VoidCallback? sent;

  @override
  Widget build(BuildContext context) => NetCard('Wyczyść wszystkie dane', [
    Text(
      testBase
          ? 'Usuwa dane testowe z serwera i urządzeń z bazą testową. Dane '
                'główne i konta zostają. Przed czyszczeniem powstaje kopia.'
          : app.sync.loggedIn
          ? 'Usuwa klientów, wyceny, zlecenia, protokoły, cennik, magazyn i '
                'zdjęcia z serwera i ze wszystkich urządzeń. Konta zostają. '
                'Przed czyszczeniem powstaje kopia.'
          : 'Usuwa wszystkie dane z tego urządzenia. Przed czyszczeniem '
                'powstaje kopia bazy.',
    ),
    OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.error,
      ),
      onPressed: () async {
        final done = await showDialog<bool>(
          context: context,
          builder: (_) => _WipeDialog(app, testBase),
        );
        if (done != true || !context.mounted) return;
        final server = app.sync.loggedIn;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              server
                  ? 'Serwer wyczyści dane w ciągu minuty. Urządzenia zrobią to '
                        'przy następnej synchronizacji.'
                  : 'Wyczyszczone. Kopia: przed-wyczyszczeniem.db',
            ),
          ),
        );
        sent?.call();
      },
      child: const Text('Wyczyść…'),
    ),
  ]);
}

class _WipeDialog extends StatefulWidget {
  const _WipeDialog(this.app, this.testBase);
  final AppData app;
  final bool testBase;
  @override
  State<_WipeDialog> createState() => _WipeDialogState();
}

class _WipeDialogState extends State<_WipeDialog> {
  final secret = TextEditingController(), word = TextEditingController();
  late final lock = AppLock(widget.app.databases?.root ?? widget.app.directory);

  /// '' = główne, 'test' = tylko testowe, 'wszystko' = jedne i drugie.
  String what = '';
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    secret.dispose();
    word.dispose();
    super.dispose();
  }

  Future<void> run() async {
    final app = widget.app;
    final sync = app.sync;
    if (word.text.trim().toUpperCase() != wipeWord) {
      setState(() => error = 'Przepisz słowo $wipeWord.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (sync.loggedIn) {
        // hasło sprawdza serwer, zanim cokolwiek o nim usłyszy skrypt
        await Api(sync.server).call(
          'POST',
          '$usersPath/auth-with-password',
          body: {'identity': sync.email, 'password': secret.text},
        );
        await askServer(
          sync.api,
          widget.testBase || what == 'test' ? 'wyczysc-test' : 'wyczysc',
          what == 'wszystko' ? 'wszystko' : '',
        );
      } else {
        if (lock.enabled && !await lock.check(secret.text)) {
          throw const FormatException('Zły PIN.');
        }
        wipeData(app.db, app.directory);
        app.revision.value++;
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is FormatException ? e.message : describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = widget.app.sync.loggedIn;
    return AlertDialog(
      title: Text(
        widget.testBase ? 'Wyczyścić dane testowe?' : 'Wyczyścić wszystko?',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            if (online)
              const Text(
                'Najpierw zaktualizuj i zsynchronizuj wszystkie urządzenia. '
                'Starsza wersja programu odesłałaby swoje dane z powrotem.',
              ),
            if (online || lock.enabled)
              TextField(
                controller: secret,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: online
                      ? 'Hasło do konta właściciela'
                      : 'PIN do programu',
                ),
              ),
            TextField(
              controller: word,
              decoration: const InputDecoration(
                labelText: 'Przepisz: $wipeWord',
              ),
            ),
            if (online && !widget.testBase)
              RadioGroup<String>(
                groupValue: what,
                onChanged: (v) => setState(() => what = v!),
                child: Column(
                  children: [
                    for (final (value, label) in [
                      ('', 'Dane główne'),
                      ('test', 'Tylko dane testowe'),
                      ('wszystko', 'Główne i testowe'),
                    ])
                      RadioListTile(
                        contentPadding: EdgeInsets.zero,
                        value: value,
                        title: Text(label),
                      ),
                  ],
                ),
              ),
            if (error.isNotEmpty)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
          onPressed: busy ? null : run,
          child: const Text('Wyczyść'),
        ),
      ],
    );
  }
}
