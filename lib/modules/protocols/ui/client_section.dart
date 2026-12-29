import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/clients/ui/contact.dart';
import 'package:obwod/modules/protocols/data/client_data.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Dane klienta w protokole. Każda zmiana zostaje w protokole, a do kartoteki
/// trafia dopiero po „Zapisz w karcie klienta”.
class ClientSection extends StatefulWidget {
  const ClientSection(
    this.app,
    this.p, {
    required this.onChoose,
    required this.change,
    super.key,
  });
  final AppData app;
  final Protocol p;
  final VoidCallback onChoose;
  final void Function(VoidCallback) change;

  @override
  State<ClientSection> createState() => _ClientSectionState();
}

class _ClientSectionState extends State<ClientSection> {
  /// Odświeża pola po przywróceniu danych z karty.
  int restored = 0;
  String? error;

  Protocol get p => widget.p;

  Widget field(Client card, ClientField f, String label) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextFormField(
      key: ValueKey('${f.key} ${card.id} $restored'),
      initialValue: clientValue(p, card, f),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      keyboardType: switch (f) {
        ClientField.phone => TextInputType.phone,
        ClientField.email => TextInputType.emailAddress,
        ClientField.zip => TextInputType.number,
        _ => null,
      },
      inputFormatters: switch (f) {
        ClientField.phone => phoneInput,
        ClientField.zip => zipInput,
        _ => null,
      },
      textCapitalization: f == ClientField.email
          ? TextCapitalization.none
          : TextCapitalization.words,
      onChanged: (v) {
        error = null;
        widget.change(() => setClientValue(p, card, f, v.trim()));
      },
    ),
  );

  void save(Client card) {
    final wrong = phoneError(clientValue(p, card, ClientField.phone));
    if (wrong != null) {
      setState(() => error = wrong);
      return;
    }
    saveToCard(p, card);
    widget.app.clients.save(card);
    widget.change(() => error = null);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.app.clients.byId(p.clientId);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_outline),
          title: Text(
            card == null ? 'Wybierz klienta' : protocolClient(p, card)!.title,
          ),
          subtitle: card == null
              ? const Text('z kartoteki albo nowy')
              : const Text('dotknij, aby zmienić klienta'),
          onTap: widget.onChoose,
        ),
        if (card != null)
          Card(
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text('Dane klienta'),
              subtitle: Text(
                [
                  protocolClient(p, card)!.fullAddress,
                  clientValue(p, card, ClientField.phone),
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              initiallyExpanded: differsFromCard(p, card),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                field(card, ClientField.name, 'Nazwa klienta'),
                field(card, ClientField.phone, 'Telefon'),
                field(card, ClientField.email, 'E-mail'),
                field(card, ClientField.address, 'Ulica i numer'),
                field(card, ClientField.zip, 'Kod pocztowy'),
                field(card, ClientField.city, 'Miejscowość'),
              ],
            ),
          ),
        if (card != null && differsFromCard(p, card))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Dane różnią się od karty klienta. Teraz obowiązują tylko '
                    'w tym protokole.',
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (widget.app.access.edits('client'))
                        FilledButton(
                          onPressed: () => save(card),
                          child: const Text('Zapisz w karcie klienta'),
                        ),
                      OutlinedButton(
                        onPressed: () => widget.change(() {
                          useCard(p);
                          restored++;
                          error = null;
                        }),
                        child: const Text('Przywróć z karty'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
