import 'package:flutter/material.dart';
import 'package:obwod/core/ui/data_list.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/ui/pairing_screen.dart';
import 'package:obwod/modules/server/ui/server_backup_view.dart';
import 'package:obwod/modules/sync/ui/login_form.dart';

/// Serwer synchronizacji uruchamiany na tym komputerze.
class ServerScreen extends StatefulWidget {
  const ServerScreen(this.app, {super.key, this.server});
  final AppData app;
  final LocalServer? server;
  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  late final server =
      widget.server ??
      localServer(widget.app.databases?.root ?? widget.app.directory);
  bool running = false;
  String busy = '';
  String error = '';

  @override
  void initState() {
    super.initState();
    check();
  }

  Future<void> check() async {
    final now = await server.running();
    if (mounted) setState(() => running = now);
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() => error = '');
    try {
      await action();
    } catch (e) {
      error = describeError(e);
    }
    busy = '';
    await check();
  }

  Future<void> start() => run(() async {
    if (!server.installed) {
      setState(() => busy = 'Pobieranie serwera…');
      await server.install((percent) {
        if (mounted) setState(() => busy = 'Pobieranie serwera… $percent%');
      });
    }
    if (mounted) setState(() => busy = 'Uruchamianie…');
    await server.start();
  });

  /// Czy program synchronizuje się z tym właśnie serwerem.
  bool get connected {
    final sync = widget.app.sync;
    if (!sync.loggedIn) return false;
    final uri = Uri.parse(sync.server);
    return (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
        uri.port == server.port;
  }

  Future<void> signIn({required bool create}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Konto na tym serwerze')),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Narrow(
                width: 420,
                child: LoginForm(
                  widget.app,
                  address: '127.0.0.1:${server.port}',
                  create: create,
                  onDone: () => Navigator.pop(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final control = <Widget>[
      const Text(
        'Ten komputer może być serwerem synchronizacji dla telefonu i '
        'innych urządzeń. Działa tylko wtedy, gdy komputer jest włączony, a '
        'program otwarty. Jeśli masz serwer na Proxmoksie, nie musisz tego '
        'włączać: zaloguj się do niego w oknie „Synchronizacja”.',
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          running ? Icons.check_circle : Icons.stop_circle_outlined,
        ),
        title: Text(running ? 'Serwer działa' : 'Serwer zatrzymany'),
        subtitle: Text(
          busy.isNotEmpty
              ? busy
              : !server.installed
              ? 'Przy pierwszym uruchomieniu program pobierze PocketBase '
                    '$pocketbaseVersion (potrzebny internet).'
              : 'Port ${server.port}',
        ),
      ),
      if (error.isNotEmpty)
        Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (running)
        OutlinedButton(
          onPressed: busy.isNotEmpty ? null : () => run(server.stop),
          child: const Text('Zatrzymaj serwer'),
        )
      else
        FilledButton(
          onPressed: busy.isNotEmpty ? null : start,
          child: Text(
            server.installed ? 'Uruchom serwer' : 'Pobierz i uruchom',
          ),
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Uruchamiaj razem z programem'),
        value: server.autostart,
        onChanged: (v) => setState(() => server.autostart = v),
      ),
    ];
    final connect = <Widget>[
      if (running && !connected) ...[
        const Divider(),
        if (widget.app.sync.loggedIn)
          Text(
            'Teraz synchronizujesz z ${widget.app.sync.server}. Zalogowanie '
            'tutaj przełączy program na serwer na tym komputerze i wyśle na '
            'niego dane z tego urządzenia.',
          ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => signIn(create: true),
          child: const Text('Utwórz pierwsze konto właściciela'),
        ),
        TextButton(
          onPressed: () => signIn(create: false),
          child: const Text('Mam już konto na tym serwerze'),
        ),
        const Text(
          'Na nowym serwerze załóż konto od razu: dopóki go nie ma, może to '
          'zrobić każdy w Twojej sieci.',
        ),
      ],
      if (running && connected) ...[
        const Divider(),
        FilledButton.icon(
          icon: const Icon(Icons.qr_code_2),
          label: const Text('Połącz telefon (kod QR)'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => PairingScreen(widget.app)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Gdy telefon się nie łączy, odblokuj port ${server.port} w '
          'zaporze komputera. Na Windowsie zgódź się na pytanie zapory, na '
          'Fedorze w terminalu:\n'
          'sudo firewall-cmd --permanent --add-port=${server.port}/tcp\n'
          'sudo firewall-cmd --reload',
        ),
      ],
      ServerBackupView(server, onChanged: check),
      SelectableText('Dane serwera: ${server.dataDirectory}'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Serwer na tym komputerze')),
      body: isWide(context)
          ? Columns([control, connect])
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [...control, ...connect],
            ),
    );
  }
}
