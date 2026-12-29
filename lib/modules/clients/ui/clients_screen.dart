import 'package:flutter/material.dart';

import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/ui/client_screen.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/clients/ui/client_dialog.dart';

class ClientsScreen extends StatefulWidget {
  const ClientsScreen(this.app, {super.key});
  final AppData app;
  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  String query = '';

  Future<void> open(Client c) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ClientScreen(widget.app, c)),
    );
    if (mounted) setState(() {});
  }

  Future<void> add() async {
    final c = Client();
    final saved = await showClientDialog(context, c, offerOpen: true);
    if (saved == null) return;
    widget.app.clients.save(c);
    if (!mounted) return;
    setState(() {});
    if (saved == ClientSaved.open) await open(c);
  }

  Future<void> remove(Client c) async {
    if (!await confirm(
      context,
      'Usunąć klienta ${c.title}? Wyceny i protokoły '
      'zostaną jako „Bez klienta”, a zdjęć i opisów '
      'prac nie będzie już widać.',
    )) {
      return;
    }
    widget.app.clients.delete(c.id);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= tableFrom;
    final columns = [
      column('Klient', flex: 2),
      column('Adres', flex: 3),
      column('Telefon', width: 160),
      column('E-mail', flex: 2),
    ];
    final list = widget.app.clients
        .all()
        .where((c) => matches(c.searchText, query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Klienci')),
      bottomNavigationBar: !widget.app.access.edits('client')
          ? null
          : ActionBar([BarAction('Dodaj klienta', add, accent: true)]),
      body: Column(
        children: [
          SearchField(
            hint: 'Szukaj klienta…',
            onChanged: (v) => setState(() => query = v),
          ),
          Expanded(
            child: AppearList(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              header: [if (wide) TableLine(columns)],
              count: list.length,
              item: (context, n) {
                final c = list[n];
                if (wide) {
                  return TableLine(
                    columns,
                    onTap: () => open(c),
                    end: !widget.app.access.deletes('client')
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Usuń',
                            onPressed: () => remove(c),
                          ),
                    cells: [
                      Text(c.title),
                      Text(c.fullAddress),
                      Text(c.phone),
                      Text(c.email),
                    ],
                  );
                }
                return Card(
                  child: ListTile(
                    title: Text(c.title),
                    subtitle: Text(
                      [
                        c.fullAddress,
                        c.phone,
                      ].where((s) => s.isNotEmpty).join(' · '),
                    ),
                    onTap: () => open(c),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.app.access.deletes('client'))
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Usuń',
                            onPressed: () => remove(c),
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
