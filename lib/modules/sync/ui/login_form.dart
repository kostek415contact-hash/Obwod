import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/sync/data/api.dart';

/// Logowanie do serwera albo założenie pierwszego konta właściciela.
class LoginForm extends StatefulWidget {
  const LoginForm(this.app, {super.key, this.onDone});
  final AppData app;
  final VoidCallback? onDone;
  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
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
      field(server, 'Adres serwera, np. 192.168.1.50:8090'),
      field(email, 'E-mail'),
      field(password, 'Hasło', hidden: true),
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
