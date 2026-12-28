import 'package:flutter/material.dart';
import 'package:obwod/modules/protocols/ui/new_protocol.dart';

import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/ui/contact.dart';
import 'package:obwod/modules/protocols/ui/files_section.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
export 'package:obwod/modules/protocols/data/defaults.dart' show blankProtocol;
import 'package:obwod/modules/protocols/data/reminders.dart';

Color verdictColor(Verdict v) => switch (v) {
  Verdict.ok => Colors.green,
  Verdict.fail => Colors.red,
  Verdict.incomplete => Colors.orange,
};

IconData verdictIcon(Verdict v) => switch (v) {
  Verdict.ok => Icons.check_circle,
  Verdict.fail => Icons.cancel,
  Verdict.incomplete => Icons.help,
};

class ProtocolsScreen extends StatefulWidget {
  const ProtocolsScreen(this.app, {super.key});
  final AppData app;
  @override
  State<ProtocolsScreen> createState() => _ProtocolsScreenState();
}

class _ProtocolsScreenState extends State<ProtocolsScreen> {
  String query = '';

  Future<void> open(Protocol p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProtocolEditor(widget.app, p)),
    );
    if (mounted) setState(() {});
  }

  List<Widget> dueSoon() {
    final list = reminders(widget.app.protocols.all());
    if (list.isEmpty) return [];
    return [
      Card(
        margin: const EdgeInsets.all(8),
        child: ExpansionTile(
          shape: const Border(),
          initiallyExpanded: list.first.days < 0,
          leading: Icon(
            Icons.notifications_active_outlined,
            color: list.first.days < 0 ? Colors.red : Colors.orange,
          ),
          title: Text('Przeglądy do zrobienia: ${list.length}'),
          children: [
            for (final r in list)
              () {
                final client = widget.app.clients.byId(r.protocol.clientId);
                return ListTile(
                  title: Text(client?.title ?? r.protocol.title),
                  subtitle: Text(
                    '${formatDay(r.due.millisecondsSinceEpoch)}, ${r.label}',
                  ),
                  trailing: client == null
                      ? null
                      : ContactButtons(client, compact: true),
                  onTap: () => open(r.protocol),
                );
              }(),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final p in widget.app.protocols.all())
        (
          protocol: p,
          client: widget.app.clients.byId(p.clientId)?.name ?? 'Bez klienta',
        ),
    ].where((r) => matches('${r.client} ${r.protocol.title}', query)).toList();
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final data = OutlinedButton.icon(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => ProtocolDataScreen(widget.app)),
      ),
      icon: const Icon(Icons.badge_outlined),
      label: const Text('Dane do protokołów'),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Protokoły'),
        actions: [
          if (wide)
            Padding(padding: const EdgeInsets.only(right: 12), child: data),
        ],
      ),
      bottomNavigationBar: ActionBar([
        BarAction('Nowy protokół', () async {
          final p = await startProtocol(context, widget.app);
          if (p != null && mounted) await open(p);
        }, accent: true),
      ]),
      body: Column(
        children: [
          if (!wide)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
              child: SizedBox(width: double.infinity, child: data),
            ),
          SearchField(
            hint: 'Klient lub nazwa…',
            onChanged: (v) => setState(() => query = v),
          ),
          Expanded(
            child: AppearList(
              padding: const EdgeInsets.only(bottom: 88),
              header: [if (query.isEmpty) ...dueSoon()],
              count: rows.length,
              item: (context, n) {
                final r = rows[n];
                return Card(
                  child: ListTile(
                    leading: Icon(
                      verdictIcon(r.protocol.verdict),
                      color: verdictColor(r.protocol.verdict),
                    ),
                    title: Text(r.client),
                    subtitle: Text(
                      '${formatDay(r.protocol.createdAt)}  ${r.protocol.title}\nobwody: ${r.protocol.circuits.length}, ${r.protocol.verdict.label}',
                    ),
                    isThreeLine: true,
                    onTap: () => open(r.protocol),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Usuń',
                      onPressed: () async {
                        if (!await confirm(
                          context,
                          'Usunąć protokół (${r.client})?',
                        )) {
                          return;
                        }
                        widget.app.protocols.delete(r.protocol.id);
                        if (mounted) setState(() {});
                      },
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
