import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import 'clients.dart';
import 'clients_screen.dart';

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
  final picked = await showDialog<ClientChoice>(
    context: context,
    builder: (c) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: StatefulBuilder(
          builder: (c, setList) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SearchField(
                hint: 'Szukaj klienta…',
                onChanged: (v) => setList(() => query = v),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.person_add_outlined),
                      title: const Text('Nowy klient'),
                      onTap: () => Navigator.pop(c, create),
                    ),
                    if (allowNone)
                      ListTile(
                        leading: const Icon(Icons.person_off_outlined),
                        title: const Text('Bez klienta'),
                        onTap: () =>
                            Navigator.pop(c, const ClientChoice._none()),
                      ),
                    for (final k in app.clients.all())
                      if (matches('${k.name} ${k.address} ${k.phone}', query))
                        ListTile(
                          title: Text(k.name),
                          subtitle: k.address.isEmpty ? null : Text(k.address),
                          onTap: () => Navigator.pop(c, ClientChoice(k)),
                        ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Anuluj'),
                  ),
                ),
              ),
            ],
          ),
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
