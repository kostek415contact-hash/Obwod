import 'package:flutter/material.dart';

import 'package:obwod/core/ui/qr_code.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/sync/data/pairing.dart';

/// Kod QR, który telefon skanuje przy logowaniu.
class PairingScreen extends StatefulWidget {
  const PairingScreen(this.app, {super.key, this.addresses = lanAddresses});
  final AppData app;
  final Future<List<String>> Function() addresses;
  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  List<String>? servers;
  String? chosen;

  @override
  void initState() {
    super.initState();
    find();
  }

  Future<void> find() async {
    final own = Uri.parse(widget.app.sync.server);
    // „127.0.0.1” z telefonu prowadziłoby do samego telefonu
    final local = own.host == '127.0.0.1' || own.host == 'localhost';
    final list = local
        ? [for (final a in await widget.addresses()) 'http://$a:${own.port}']
        : [widget.app.sync.server];
    if (mounted) {
      setState(() {
        servers = list;
        chosen = list.firstOrNull;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = servers;
    return Scaffold(
      appBar: AppBar(title: const Text('Połącz telefon')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Narrow(
            width: 420,
            child: list == null
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                ? const Text(
                    'Komputer nie ma adresu w sieci domowej. Połącz go z '
                    'routerem i otwórz to okno jeszcze raz.',
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'W programie na telefonie: Konto → „Zeskanuj kod z '
                        'komputera”, potem wpisz hasło. Telefon musi być w tej '
                        'samej sieci (albo przez VPN).',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      QrCode(
                        pairingCode(chosen!, widget.app.sync.email),
                        size: 260,
                      ),
                      const SizedBox(height: 12),
                      SelectableText(chosen!),
                      if (list.length > 1) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Komputer ma kilka adresów. Jeśli telefon się nie '
                          'łączy, wybierz inny:',
                          textAlign: TextAlign.center,
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final s in list)
                              ChoiceChip(
                                label: Text(Uri.parse(s).host),
                                selected: s == chosen,
                                onSelected: (_) => setState(() => chosen = s),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
