import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';
import 'package:obwod/modules/protocols/ui/new_protocol.dart';

/// Zakładanie protokołu obok listy, na szerokim ekranie.
class NewProtocolPanel extends StatefulWidget {
  const NewProtocolPanel(this.app, {required this.onCreated, super.key});
  final AppData app;
  final void Function(Protocol) onCreated;

  @override
  State<NewProtocolPanel> createState() => _NewProtocolPanelState();
}

class _NewProtocolPanelState extends State<NewProtocolPanel> {
  String? clientId;

  /// Jak w [createProtocol].
  String? start = '';

  /// Numer wpisany ręcznie; pusty: kolejny.
  String number = '';

  Future<void> choose() async {
    final choice = await pickClient(context, widget.app, allowNone: true);
    if (choice != null && mounted) {
      setState(() => clientId = choice.client?.id);
    }
  }

  Future<void> create() async {
    final p = await createProtocol(
      context,
      widget.app,
      start,
      clientId: clientId,
      number: number,
    );
    if (p != null && mounted) widget.onCreated(p);
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.app.clients.byId(clientId);
    final older = widget.app.protocols.peek().any((p) => p.circuits.isNotEmpty);
    final starts = <(String?, String)>[
      ('', 'pusty'),
      if (older) (null, 'z poprzedniego'),
      for (final name in pointSets(widget.app).keys) (name, name),
    ];
    return Section('Nowy protokół', [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.person_outline),
        title: Text(client?.title ?? 'Wybierz klienta'),
        subtitle: client == null ? const Text('można też później') : null,
        onTap: choose,
      ),
      const Text('Zacznij od'),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (value, label) in starts)
            ChoiceChip(
              label: Text(label),
              selected: start == value,
              onSelected: (_) => setState(() => start = value),
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextFormField(
        initialValue: blankProtocol(widget.app).number,
        decoration: const InputDecoration(
          labelText: 'Numer',
          border: OutlineInputBorder(),
        ),
        onChanged: (v) => number = v.trim(),
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: create, child: const Text('Utwórz')),
    ]);
  }
}
