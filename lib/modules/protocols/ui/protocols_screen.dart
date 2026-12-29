import 'package:flutter/material.dart';
import 'package:obwod/modules/protocols/data/code.dart';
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
import 'package:obwod/modules/protocols/ui/new_panel.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';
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

  /// Filtr szerokiej listy: 0 wszystkie, 1 w toku, 2 do ponowienia.
  int filter = 0;

  /// [shown] bywa wierszem listy tylko do czytania, więc edytor dostaje
  /// własną kopię z bazy.
  Future<void> open(Protocol shown) async {
    final p = widget.app.protocols.byId(shown.id) ?? shown;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProtocolEditor(widget.app, p)),
    );
    if (mounted) setState(() {});
  }

  /// Terminy kolejnych badań w tabeli, z kontaktem i nowym protokołem.
  Widget dueTable() {
    final list = reminders(widget.app.protocols.peek());
    if (list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Nie ma przeglądów w ciągu najbliższych 60 dni.'),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: Card(
        child: DataTable(
          showCheckboxColumn: false,
          columns: const [
            DataColumn(label: Text('Klient')),
            DataColumn(label: Text('Termin')),
            DataColumn(label: Text('Stan')),
            DataColumn(label: Text('')),
          ],
          rows: [
            for (final r in list)
              () {
                final client = widget.app.clients.byId(r.protocol.clientId);
                return DataRow(
                  onSelectChanged: (_) => open(r.protocol),
                  cells: [
                    DataCell(Text(client?.title ?? r.protocol.title)),
                    DataCell(Text(formatDay(r.due.millisecondsSinceEpoch))),
                    DataCell(
                      Text(
                        r.label,
                        style: TextStyle(color: r.days < 0 ? Colors.red : null),
                      ),
                    ),
                    DataCell(
                      client == null
                          ? const SizedBox.shrink()
                          : ContactButtons(client, compact: true),
                    ),
                  ],
                );
              }(),
          ],
        ),
      ),
    );
  }

  List<Widget> dueSoon() {
    final list = reminders(widget.app.protocols.peek());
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

  /// Kod QR z wydrukowanego protokołu. Inny tekst zostaje w wyszukiwarce.
  bool openCode(String scanned) {
    final id = protocolIdFrom(scanned);
    if (id == null) return false;
    final found = widget.app.protocols.peek().where((p) => p.id == id);
    if (found.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tego protokołu nie ma na tym urządzeniu. Zsynchronizuj i '
            'zeskanuj jeszcze raz.',
          ),
        ),
      );
    } else {
      open(found.first);
    }
    return true;
  }

  List<Widget> list(List<({Protocol protocol, String client})> rows) => [
    SearchField(
      hint: 'Klient, nazwa lub kod QR…',
      onChanged: (v) => setState(() => query = v),
      onCode: openCode,
    ),
    Expanded(
      child: AppearList(
        padding: const EdgeInsets.only(bottom: 88),
        header: [
          if (query.isEmpty && MediaQuery.sizeOf(context).width < railFrom)
            ...dueSoon(),
        ],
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
                '${formatDay(r.protocol.createdAt)}  ${r.protocol.title}\nobwody: ${r.protocol.circuits.length}, ${r.protocol.verdict.label}'
                '${r.protocol.stateLabel.isEmpty ? '' : ' · ${r.protocol.stateLabel}'}',
              ),
              isThreeLine: true,
              onTap: () => open(r.protocol),
              trailing:
                  !widget.app.access.deletes('protocol') || r.protocol.approved
                  ? null
                  : IconButton(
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
  ];

  @override
  Widget build(BuildContext context) {
    final names = widget.app.clients.names();
    final rows = [
      for (final p in widget.app.protocols.peek())
        (protocol: p, client: names[p.clientId] ?? 'Bez klienta'),
    ].where((r) => matches('${r.client} ${r.protocol.title}', query)).toList();
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final panel = MediaQuery.sizeOf(context).width >= railFrom;
    if (panel && filter == 1) {
      rows.removeWhere((r) => r.protocol.verdict != Verdict.incomplete);
    }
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
      bottomNavigationBar:
          MediaQuery.sizeOf(context).width >= railFrom ||
              !widget.app.access.edits('protocol')
          ? null
          : ActionBar([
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
          if (!panel)
            ...list(rows)
          else
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (final (i, name) in const [
                                'Wszystkie',
                                'W toku',
                                'Do ponowienia',
                              ].indexed)
                                ChoiceChip(
                                  label: Text(name),
                                  selected: filter == i,
                                  onSelected: (_) => setState(() => filter = i),
                                ),
                            ],
                          ),
                        ),
                        if (filter == 2)
                          Expanded(child: dueTable())
                        else
                          ...list(rows),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 380,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(0, 0, 12, 12),
                      child: NewProtocolPanel(widget.app, onCreated: open),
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
