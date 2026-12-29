import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/scanner/ui/scanner.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/pairing.dart';
import 'package:obwod/modules/sync/data/sync_auth.dart';

/// Logowanie do serwera albo założenie pierwszego konta właściciela.
class LoginForm extends StatefulWidget {
  const LoginForm(
    this.app, {
    super.key,
    this.onDone,
    this.address,
    this.create = false,
  });
  final AppData app;

  /// Adres wpisany z góry (serwer na tym komputerze).
  final String? address;

  /// Od razu zakładanie pierwszego konta.
  final bool create;
  final VoidCallback? onDone;
  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  late final server = TextEditingController(
    text: widget.address ?? startServer(),
  );
  late final email = TextEditingController(text: widget.app.sync.email);
  final password = TextEditingController();
  final repeat = TextEditingController();

  /// Zakładanie pierwszego konta zamiast logowania.
  late bool creating = widget.create;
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
        if (password.text.length < minPassword) {
          throw const FormatException(
            'Hasło musi mieć co najmniej $minPassword znaków.',
          );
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
      widget.onDone?.call();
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

  /// Telefon: adres i e-mail z kodu QR pokazanego na komputerze.
  Future<void> scanPairing() async {
    final code = await scanCode(context);
    if (code == null || !mounted) return;
    final found = readPairing(code);
    if (found == null) {
      showMessage(
        context,
        'Kod QR',
        'To nie jest kod „Połącz telefon” z programu.',
      );
      return;
    }
    setState(() {
      server.text = found.server;
      email.text = found.email;
      creating = false;
    });
  }

  Widget field(TextEditingController c, String label, {bool hidden = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          obscureText: hidden,
          keyboardType: c == email
              ? TextInputType.emailAddress
              : c == server
              ? TextInputType.url
              : null,
          autocorrect: false,
          textInputAction: c == (creating ? repeat : password)
              ? TextInputAction.done
              : TextInputAction.next,
          onSubmitted: c == (creating ? repeat : password)
              ? (_) {
                  if (!busy) login();
                }
              : null,
          // w adresie i e-mailu nie ma spacji
          inputFormatters: hidden ? null : noSpaces,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (canScan) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Zeskanuj kod z komputera'),
          onPressed: busy ? null : scanPairing,
        ),
      ],
      field(server, 'Adres serwera, np. 192.168.1.50:8090'),
      field(email, 'E-mail'),
      field(
        password,
        creating ? 'Hasło (min. $minPassword znaków)' : 'Hasło',
        hidden: true,
      ),
      if (creating) field(repeat, 'Powtórz hasło', hidden: true),
      const SizedBox(height: 12),
      mainButton(context, creating ? 'Utwórz konto i zaloguj' : 'Zaloguj', () {
        if (!busy) login();
      }),
      TextButton(
        onPressed: busy ? null : () => setState(() => creating = !creating),
        child: Text(
          creating
              ? 'Mam już konto'
              : 'Nowy serwer? Utwórz pierwsze konto właściciela',
          textAlign: TextAlign.center,
        ),
      ),
    ],
  );
}
