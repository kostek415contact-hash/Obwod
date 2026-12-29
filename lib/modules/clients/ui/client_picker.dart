import 'package:flutter/material.dart';

import 'package:obwod/modules/scanner/ui/search_field.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/clients/ui/client_dialog.dart';

/// Wynik wyboru: [client] równy null to świadome odpięcie klienta.
class ClientChoice {
  const ClientChoice(this.client);
  const ClientChoice._none() : client = null;
  final Client? client;
}

/// Wybór klienta z wyszukiwarką. Null oznacza anulowanie.
Future<ClientChoice?> pickClient(
  BuildContext context,
  AppData app, {
  bool allowNone = false,
}) async {
  var query = '';
  final create = ClientChoice(Client(id: ''));
  final picked = await showSheet<ClientChoice>(
    context,
    (c) => StatefulBuilder(
      builder: (c, setList) => SheetFrame(
        title: 'Wybierz klienta',
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Anuluj'),
          ),
        ],
        child: Column(
          children: [
            SearchField(
              hint: 'Szukaj klienta…',
              onChanged: (v) => setList(() => query = v),
            ),
            ListTile(
              leading: const Icon(Icons.person_add_outlined),
              title: const Text('Nowy klient'),
              onTap: () => Navigator.pop(c, create),
            ),
            if (allowNone)
              ListTile(
                leading: const Icon(Icons.person_off_outlined),
                title: const Text('Bez klienta'),
                onTap: () => Navigator.pop(c, const ClientChoice._none()),
              ),
            for (final k in app.clients.all())
              if (matches(k.searchText, query))
                Card(
                  child: ListTile(
                    title: Text(k.title),
                    subtitle: k.fullAddress.isEmpty
                        ? null
                        : Text(k.fullAddress),
                    onTap: () => Navigator.pop(c, ClientChoice(k)),
                  ),
                ),
          ],
        ),
      ),
    ),
  );
  if (!identical(picked, create)) return picked;
  if (!context.mounted) return null;
  // wpisane w wyszukiwarce słowo to zwykle nazwisko nowego klienta
  final added = await editClient(context, app, Client(name: query.trim()));
  return added == null ? null : ClientChoice(added);
}
