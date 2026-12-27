import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/files.dart';
import '../../core/widgets.dart';
import '../sync/api.dart';
import '../users/users.dart';
import '../users/users_screen.dart';

const _kindNames = {
  'client': 'Klient',
  'item': 'Cennik',
  'quote': 'Wycena',
  'protocol': 'Protokół',
  'shopping': 'Zakupy',
  'visit': 'Opis pracy',
  'board': 'Rozdzielnica',
  'payment': 'Wpłata',
  'job': 'Zlecenie',
  'stock': 'Magazyn',
  'photo': 'Zdjęcie',
  'company': 'Dane firmy',
};

class SyncScreen extends StatefulWidget {
  const SyncScreen(this.app, {super.key});
  final AppData app;
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late final server = TextEditingController(text: startServer());
  late final email = TextEditingController(text: widget.app.sync.email);
  final password = TextEditingController();
  final repeat = TextEditingController();

  /// Zakładanie pierwszego konta zamiast logowania.
  bool creating = false;
  bool busy = false;

  @override
  void dispose() {
    server.dispose();
    email.dispose();
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  /// W bazie testowej podpowiada ten sam serwer co w głównej, z portem danych
  /// testowych (tools/serwer-testowy.sh).
  String startServer() {
    final databases = widget.app.databases;
    final own = widget.app.sync.server;
    if (own.isNotEmpty || databases == null) return own;
    if (databases.activeId == databases.mainId) return own;
    final main = Uri.tryParse(databases.open(databases.mainId).sync.server);
    if (main == null || main.host.isEmpty || main.scheme != 'http') return own;
    return main.replace(port: 8091).toString();
  }

  Future<void> login() async {
    setState(() => busy = true);
    try {
      final databases = widget.app.databases;
      final other = databases?.sharedServer(
        databases.activeId,
        normalizeServer(server.text),
      );
      if (other != null) {
        throw FormatException(
          'Ten adres należy do bazy „$other”. Testowa i główna muszą mieć '
          'osobne dane: na tym samym serwerze to adres z portem 8091.',
        );
      }
      if (creating) {
        if (password.text.length < 8) {
          throw const FormatException('Hasło musi mieć co najmniej 8 znaków.');
        }
        if (password.text != repeat.text) {
          throw const FormatException('Hasła nie są takie same.');
        }
        await widget.app.sync.createOwner(
          server.text,
          email.text,
          password.text,
        );
        creating = false;
      } else {
        await widget.app.sync.login(server.text, email.text, password.text);
      }
      password.clear();
      repeat.clear();
      await widget.app.syncNow();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${creating ? 'Nie udało się' : 'Logowanie nieudane'}: '
              '${describeError(e)}',
            ),
          ),
        );
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Widget field(TextEditingController c, String label, {bool hidden = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          obscureText: hidden,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Synchronizacja')),
    body: ListenableBuilder(
      listenable: Listenable.merge([
        widget.app.syncStatus,
        widget.app.revision,
      ]),
      builder: (context, _) {
        final sync = widget.app.sync;
        final conflicts = sync.conflicts();
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (!sync.loggedIn) ...[
              const Text(
                'Konta pracowników zakłada właściciel w programie. Po zalogowaniu '
                'dane z tego urządzenia zostaną wysłane na serwer.',
              ),
              field(server, 'Adres serwera, np. 192.168.1.50:8090'),
              field(email, 'E-mail'),
              field(password, 'Hasło', hidden: true),
              if (creating) field(repeat, 'Powtórz hasło', hidden: true),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: busy ? null : login,
                child: Text(creating ? 'Utwórz konto i zaloguj' : 'Zaloguj'),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() => creating = !creating),
                child: Text(
                  creating
                      ? 'Mam już konto'
                      : 'Nowy serwer? Utwórz pierwsze konto właściciela',
                ),
              ),
            ] else ...[
              ListTile(
                title: Text(sync.email),
                subtitle: Text(
                  '${sync.server}\nRola: ${roleNames[sync.role] ?? sync.role}',
                ),
              ),
              if (sync.role == 'owner')
                ListTile(
                  leading: const Icon(Icons.group),
                  title: const Text('Pracownicy i uprawnienia'),
                  subtitle: sync.managesUsers
                      ? null
                      : const Text(
                          'Serwer ma starszą wersję. Zaktualizuj go: obwod-update',
                        ),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: sync.managesUsers,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => UsersScreen(widget.app)),
                  ),
                ),
              SwitchListTile(
                title: const Text('Synchronizuj automatycznie'),
                subtitle: const Text('Po każdej zmianie i co 2 minuty'),
                value: widget.app.settings.get('sync.auto') != '0',
                onChanged: (v) => setState(
                  () => widget.app.settings.set('sync.auto', v ? '1' : '0'),
                ),
              ),
              if (widget.app.heldDeletes > 0)
                Card(
                  child: ListTile(
                    title: Text(
                      'Wstrzymane usunięcia: ${widget.app.heldDeletes}',
                    ),
                    subtitle: const Text(
                      'Dużo rekordów ma zostać usuniętych naraz.',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        if (!await confirm(
                          context,
                          'Usunąć ${widget.app.heldDeletes} rekordów na '
                          'urządzeniu lub serwerze?',
                        )) {
                          return;
                        }
                        await widget.app.syncNow(confirmDeletes: true);
                      },
                      child: const Text('Potwierdź'),
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: () => widget.app.syncNow(),
                icon: const Icon(Icons.sync),
                label: const Text('Synchronizuj teraz'),
              ),
              TextButton(
                onPressed: () => setState(sync.logout),
                child: const Text('Wyloguj (dane zostają na urządzeniu)'),
              ),
            ],
            const SizedBox(height: 8),
            Text(widget.app.syncStatus.value),
            if (sync.backupFiles().isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  final file = sync.backupFiles().first;
                  final bytes = await file.readAsBytes();
                  if (context.mounted) {
                    await deliverFile(
                      context,
                      file.uri.pathSegments.last,
                      bytes,
                      'application/octet-stream',
                    );
                  }
                },
                icon: const Icon(Icons.history),
                label: Text(
                  'Zapisz ostatnią kopię automatyczną (jest: ${sync.backupFiles().length})',
                ),
              ),
            if (conflicts.isNotEmpty) ...[
              const Divider(height: 32),
              const Text('Odłożone zmiany (obowiązuje wersja z serwera)'),
              for (final c in conflicts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${_kindNames[c.kind]}: ${c.title}'),
                  subtitle: Text(c.reason),
                  trailing: Wrap(
                    children: [
                      TextButton(
                        onPressed: () async {
                          if (!await confirm(
                            context,
                            'Przywrócić swoją wersję? Zastąpi cały dokument, także '
                            'zmiany innych osób.',
                          )) {
                            return;
                          }
                          setState(() => sync.restore(c));
                          widget.app.revision.value++;
                        },
                        child: const Text('Przywróć'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Odrzuć',
                        onPressed: () => setState(() => sync.dismiss(c)),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
