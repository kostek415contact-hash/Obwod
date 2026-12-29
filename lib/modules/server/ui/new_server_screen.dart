import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/modules/server/data/discover.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/ui/server_screen.dart';
import 'package:obwod/modules/sync/ui/login_form.dart';

const _script =
    'https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/'
    'tools/proxmox-obwod.sh';

/// Polecenie dla konsoli hosta Proxmox.
const installCommand = 'bash -c "\$(curl -fsSL $_script)"';

/// Sam kod dostępu dla kontenera, który już działa.
String tokenCommand(String container) =>
    '$installCommand obwod token $container';

Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Skopiowane')));
  }
}

/// Polecenie do skopiowania, na ciemnym tle jak w konsoli.
class CommandBox extends StatelessWidget {
  const CommandBox(this.command, {super.key});
  final String command;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF17191C),
          borderRadius: BorderRadius.circular(10),
        ),
        child: SelectableText(
          command,
          style: const TextStyle(
            color: Color(0xFFF2F3F4),
            fontFamily: 'monospace',
            fontSize: 12,
          ),
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        icon: const Icon(Icons.copy),
        label: const Text('Kopiuj polecenie'),
        onPressed: () => copyText(context, command),
      ),
    ],
  );
}

/// Od zera do pierwszego konta: gdzie serwer, jak go znaleźć, logowanie.
class NewServerScreen extends StatefulWidget {
  const NewServerScreen(this.app, {super.key, this.addresses, this.find});
  final AppData app;

  /// Podmieniane w testach.
  final Future<List<String>> Function()? addresses;
  final Future<List<String>> Function(List<String> own)? find;

  @override
  State<NewServerScreen> createState() => _NewServerScreenState();
}

class _NewServerScreenState extends State<NewServerScreen> {
  final manual = TextEditingController();
  List<String>? found;
  int? progress;
  String note = '';

  @override
  void dispose() {
    manual.dispose();
    super.dispose();
  }

  Future<void> search() async {
    setState(() {
      progress = 0;
      found = null;
      note = '';
    });
    try {
      final own = await (widget.addresses ?? lanAddresses)();
      if (own.isEmpty) {
        note = 'To urządzenie nie jest w żadnej sieci domowej.';
      } else {
        found =
            await (widget.find?.call(own) ??
                findServers(
                  own,
                  progress: (p) {
                    if (mounted) setState(() => progress = p);
                  },
                ));
      }
    } catch (e) {
      note = describeError(e);
    }
    if (mounted) setState(() => progress = null);
  }

  Future<void> signIn(String address, {required bool create}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Konto na serwerze')),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Narrow(
                width: 420,
                child: LoginForm(
                  widget.app,
                  address: address,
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
    final where = <Widget>[
      const _Title('1. Zainstaluj serwer na Proxmoksie (zalecane)'),
      const Text(
        'W panelu Proxmox kliknij nazwę serwera, potem Shell, i wklej. '
        'Skrypt zakłada kontener, instaluje serwer, włącza kopie i '
        'aktualizacje, a na końcu daje kod do zarządzania nim z programu.',
      ),
      const SizedBox(height: 8),
      const CommandBox(installCommand),
      if (canRunServer)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.computer),
          title: const Text('Albo na tym komputerze'),
          subtitle: const Text('Działa tylko, gdy komputer jest włączony'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => ServerScreen(widget.app)),
          ),
        ),
    ];
    final connect = <Widget>[
      const _Title('2. Znajdź serwer'),
      FilledButton.icon(
        icon: const Icon(Icons.search),
        label: const Text('Szukaj w sieci domowej'),
        onPressed: progress != null ? null : search,
      ),
      if (progress != null) ...[
        const SizedBox(height: 8),
        LinearProgressIndicator(value: progress! / 100),
      ],
      if (note.isNotEmpty) Text(note),
      if (found != null && found!.isEmpty)
        const Text(
          'Nic nie odpowiada. Sprawdź, czy serwer jest włączony i w tej samej '
          'sieci, albo wpisz adres.',
        ),
      for (final url in found ?? const <String>[])
        Card(
          child: ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(url),
            subtitle: url.endsWith(':8091') ? const Text('Dane testowe') : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => signIn(url, create: false),
          ),
        ),
      const SizedBox(height: 8),
      TextField(
        controller: manual,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          labelText: 'Albo adres, np. 192.168.1.20:8090',
        ),
        onChanged: (_) => setState(() {}),
      ),
      const _Title('3. Konto'),
      for (final (label, create) in [
        ('Utwórz pierwsze konto właściciela', true),
        ('Mam już konto', false),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton(
            onPressed: manual.text.trim().isEmpty
                ? null
                : () => signIn(manual.text.trim(), create: create),
            child: Text(label),
          ),
        ),
      const Text(
        'Na nowym serwerze załóż konto od razu: dopóki go nie ma, może to '
        'zrobić każdy w Twojej sieci.',
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Nowy serwer')),
      body: isWide(context)
          ? Columns([where, connect])
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [...where, ...connect],
            ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}
