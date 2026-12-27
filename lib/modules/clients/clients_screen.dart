import 'package:flutter/material.dart';

import '../../core/motion.dart';
import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import 'client_screen.dart';
import 'clients.dart';
import 'contact.dart';

Future<Client?> editClient(BuildContext context, AppData app, Client c) async {
  final v = await askFields(context, 'Klient', {
    'Imię i nazwisko / firma': c.name,
    'Telefon': c.phone,
    'Adres': c.address,
  }, validate: (v) => v[0].isEmpty ? 'Podaj nazwę klienta.' : phoneError(v[1]));
  if (v == null) return null;
  c
    ..name = v[0]
    ..phone = v[1]
    ..address = v[2];
  app.clients.save(c);
  return c;
}

class ClientsScreen extends StatefulWidget {
  const ClientsScreen(this.app, {super.key});
  final AppData app;
  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  String query = '';

  Future<void> edit(Client c) async {
    await editClient(context, widget.app, c);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.app.clients
        .all()
        .where((c) => matches('${c.name} ${c.address} ${c.phone}', query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Klienci')),
      bottomNavigationBar: ActionBar([
        BarAction('Dodaj klienta', () => edit(Client()), accent: true),
      ]),
      body: Column(
        children: [
          SearchField(
            hint: 'Szukaj klienta…',
            onChanged: (v) => setState(() => query = v),
          ),
          Expanded(
            child: AppearList(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              count: list.length,
              item: (context, n) {
                final c = list[n];
                return Card(
                  child: ListTile(
                    title: Text(c.name),
                    subtitle: Text(
                      [
                        c.address,
                        c.phone,
                      ].where((s) => s.isNotEmpty).join(' · '),
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ClientScreen(widget.app, c),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Usuń',
                          onPressed: () async {
                            if (!await confirm(
                              context,
                              'Usunąć klienta ${c.name}? Wyceny i protokoły '
                              'zostaną jako „Bez klienta”, a zdjęć i opisów '
                              'prac nie będzie już widać.',
                            )) {
                              return;
                            }
                            widget.app.clients.delete(c.id);
                            if (mounted) setState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
