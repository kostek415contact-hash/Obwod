import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../clients/client_screen.dart';
import '../clients/contact.dart';
import 'protocol_editor.dart';
import 'protocols.dart';
import 'reminders.dart';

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

/// Wykonawca i miernik przechodzą z ostatniego protokołu.
Protocol blankProtocol(AppData app) {
  final last = app.protocols.all().firstOrNull;
  final d = DateTime.now();
  final thisYear = app.protocols.all().where(
    (p) => DateTime.fromMillisecondsSinceEpoch(p.createdAt).year == d.year,
  );
  return Protocol(
    extra: {
      for (final k in ['inspectorCert', 'supervisorCert', 'meterSerial'])
        k: last?.text(k) ?? '',
    },
    number:
        '${thisYear.length + 1}/${d.month.toString().padLeft(2, '0')}/${d.year}',
    supervisor: last?.supervisor ?? '',
    norms: last == null || last.norms == previousDefaultNorms
        ? defaultNorms
        : last.norms,
    inspector: last?.inspector ?? '',
    meter: last?.meter ?? 'Sonel MPI-520',
  );
}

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
                  title: Text(client?.name ?? r.protocol.title),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Protokoły')),
      bottomNavigationBar: ActionBar([
        BarAction(
          'Nowy protokół',
          () => open(blankProtocol(widget.app)),
          accent: true,
        ),
      ]),
      body: Column(
        children: [
          SearchField(
            hint: 'Klient lub nazwa…',
            onChanged: (v) => setState(() => query = v),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                if (query.isEmpty) ...dueSoon(),
                for (final r in rows)
                  Card(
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
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
