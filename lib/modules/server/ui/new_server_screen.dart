import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/server/data/discover.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/ui/server_screen.dart';
import 'package:obwod/modules/sync/ui/login_form.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';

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

enum _Where { proxmox, here, existing }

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
  _Where where = _Where.proxmox;
  String chosen = '';
  List<String>? found;
  int? progress;
  String note = '';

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

  @override
  Widget build(BuildContext context) {
    final choice = <Widget>[
      NetCard('Gdzie ma działać?', [
        RadioGroup<_Where>(
          groupValue: where,
          onChanged: (v) => setState(() => where = v!),
          child: Column(
            children: [
              const RadioListTile(
                value: _Where.proxmox,
                title: Text('Proxmox'),
                subtitle: Text('Zalecane, działa cały czas'),
              ),
              if (canRunServer)
                const RadioListTile(
                  value: _Where.here,
                  title: Text('Ten komputer'),
                  subtitle: Text('Tylko gdy włączony'),
                ),
              const RadioListTile(
                value: _Where.existing,
                title: Text('Mam już serwer'),
              ),
            ],
          ),
        ),
      ]),
      if (where == _Where.proxmox)
        const NetCard('1. Wklej w konsoli Proxmox', [
          Text(
            'W panelu Proxmox kliknij nazwę serwera, potem Shell. Skrypt '
            'zakłada kontener, instaluje serwer, włącza kopie i aktualizacje, '
            'a na końcu daje kod do zarządzania nim z programu.',
          ),
          SizedBox(height: 8),
          CommandBox(installCommand),
        ]),
      if (where == _Where.here)
        NetCard('1. Zainstaluj na tym komputerze', [
          const Text(
            'Pobiera serwer, sprawdza sumę kontrolną i uruchamia go tutaj.',
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => ServerScreen(widget.app)),
            ),
            child: const Text('Zainstaluj tutaj'),
          ),
        ]),
    ];
    final connect = <Widget>[
      if (where != _Where.here) ...[
        NetCard('2. Znajdź serwer', [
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
              'Nic nie odpowiada. Sprawdź, czy serwer jest włączony i w tej '
              'samej sieci, albo wpisz adres niżej.',
            ),
          for (final url in found ?? const <String>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                url == chosen ? Icons.check_circle : Icons.dns_outlined,
              ),
              title: Text(url),
              subtitle: url.endsWith(':8091')
                  ? const Text('Dane testowe')
                  : null,
              onTap: () => setState(() => chosen = url),
            ),
        ]),
        NetCard(
          where == _Where.proxmox ? '3. Konto właściciela' : '3. Logowanie',
          [
            if (where == _Where.proxmox)
              const Text(
                'Na nowym serwerze załóż konto od razu: dopóki go nie ma, może '
                'to zrobić każdy w Twojej sieci.',
              ),
            // nowy klucz: formularz bierze wybrany adres i właściwy tryb
            LoginForm(
              widget.app,
              key: ValueKey('$where $chosen'),
              address: chosen.isEmpty ? null : chosen,
              create: where == _Where.proxmox,
              onDone: () => setState(() {}),
            ),
          ],
        ),
      ],
    ];
    return NetFrame(
      widget.app,
      tab: NetTab.fresh,
      title: 'Nowy serwer',
      body: netColumns(context, [choice, connect]),
    );
  }
}
