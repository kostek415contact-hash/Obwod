import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/modules/sync/data/sync_auth.dart';
import 'package:obwod/modules/users/data/devices.dart';
import 'package:obwod/modules/users/data/users.dart';

/// Urządzenia z dostępem do serwera i wylogowanie zgubionego.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen(this.app, {super.key, this.signOutMine = false});
  final AppData app;

  /// Od razu okno „Wyloguj wszystkie moje urządzenia”.
  final bool signOutMine;
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<Device>? devices;
  Map<String, User> users = {};
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
    if (widget.signOutMine) {
      WidgetsBinding.instance.addPostFrameCallback((_) => changeOwn());
    }
  }

  Future<void> load() async {
    final sync = widget.app.sync;
    try {
      final found = await DeviceRepo(sync.api).all();
      final people = sync.role == 'owner'
          ? await UserRepo(sync.api).all()
          : <User>[];
      if (mounted) {
        setState(() {
          devices = found;
          users = {for (final u in people) u.id: u};
          error = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          devices = [];
          error =
              'Nie można pobrać listy: ${describeError(e)}. Serwer może mieć '
              'starszą wersję (obwod-update).';
        });
      }
    }
  }

  /// Pola haseł w oknie; null po anulowaniu.
  Future<List<String>?> ask(String title, String text, List<String> labels) {
    final fields = [for (final _ in labels) TextEditingController()];
    return showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text),
              for (var i = 0; i < labels.length; i++)
                TextField(
                  controller: fields[i],
                  obscureText: true,
                  decoration: InputDecoration(labelText: labels[i]),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, [for (final f in fields) f.text]),
            child: const Text('Zmień hasło'),
          ),
        ],
      ),
    );
  }

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  String? invalid(String password, String repeat) =>
      password.length < minPassword
      ? 'Hasło musi mieć co najmniej $minPassword znaków.'
      : password != repeat
      ? 'Hasła nie są takie same.'
      : null;

  Future<void> changeOwn() async {
    final given = await ask(
      'Zmień moje hasło',
      'Wyloguje to wszystkie Twoje urządzenia. Na tym zalogujesz się od razu '
          'nowym hasłem.',
      ['Obecne hasło', 'Nowe hasło (min. $minPassword)', 'Powtórz nowe'],
    );
    if (given == null || !mounted) return;
    final problem = invalid(given[1], given[2]);
    if (problem != null) return say(problem);
    try {
      await widget.app.sync.changePassword(given[0], given[1]);
      if (mounted) say('Hasło zmienione. Pozostałe urządzenia są wylogowane.');
      await load();
    } catch (e) {
      if (mounted) say('Nie udało się: ${describeError(e)}');
    }
  }

  Future<void> signOut(User user) async {
    final given = await ask(
      'Wyloguj: ${user.title}',
      'Serwer nie umie wylogować jednego urządzenia. Nowe hasło wyloguje '
          'WSZYSTKIE urządzenia tej osoby; podaj je jej.',
      ['Nowe hasło (min. $minPassword)', 'Powtórz'],
    );
    if (given == null || !mounted) return;
    final problem = invalid(given[0], given[1]);
    if (problem != null) return say(problem);
    try {
      await UserRepo(widget.app.sync.api).save(user, password: given[0]);
      if (mounted) say('${user.title}: wylogowano wszystkie urządzenia.');
    } catch (e) {
      if (mounted) say('Nie udało się: ${describeError(e)}');
    }
  }

  Future<void> forget(Device d) async {
    if (!await confirm(
      context,
      'Usunąć „${d.name}” z listy? To go nie wyloguje.',
    )) {
      return;
    }
    try {
      await DeviceRepo(widget.app.sync.api).forget(d);
      await load();
    } catch (e) {
      if (mounted) say('Nie udało się: ${describeError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.app.sync;
    final list = devices;
    return Scaffold(
      appBar: AppBar(title: const Text('Urządzenia i hasło')),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                FilledButton.tonalIcon(
                  onPressed: changeOwn,
                  icon: const Icon(Icons.password),
                  label: const Text('Zmień moje hasło'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Zgubiony telefon: zmiana hasła wylogowuje wszystkie '
                  'urządzenia tej osoby. Dane, które już na nim są, zostają, '
                  'dlatego ustaw PIN (Ustawienia → Zabezpieczenia).',
                ),
                if (error.isNotEmpty)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                for (final d in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.devices),
                    title: Text(
                      '${d.name}${d.device == sync.device ? ' (to urządzenie)' : ''}',
                    ),
                    subtitle: Text(
                      [
                        if (users[d.user] case final u?) u.title,
                        if (d.seen case final seen?)
                          'ostatnio ${formatDay(seen.millisecondsSinceEpoch)}',
                        if (d.version.isNotEmpty) 'wersja ${d.version}',
                      ].join(' · '),
                    ),
                    trailing: Wrap(
                      children: [
                        if (d.user != sync.userId)
                          if (users[d.user] case final u?)
                            TextButton(
                              onPressed: () => signOut(u),
                              child: const Text('Wyloguj'),
                            ),
                        IconButton(
                          tooltip: 'Usuń z listy',
                          icon: const Icon(Icons.close),
                          onPressed: () => forget(d),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
