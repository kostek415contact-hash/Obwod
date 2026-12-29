part of 'client_screen.dart';

/// Rozdzielnice i protokoły klienta.
extension _Install on _ClientScreenState {
  List<Widget> installTab(List<Protocol> protocols, {required bool wide}) {
    final app = widget.app;
    return <Widget>[
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (app.access.edits('board'))
            OutlinedButton.icon(
              icon: const Icon(Icons.electrical_services),
              label: const Text('Nowa rozdzielnica'),
              onPressed: newBoard,
            ),
          if (app.access.edits('protocol'))
            OutlinedButton.icon(
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Nowy protokół'),
              onPressed: () async {
                final p = await startProtocol(
                  context,
                  app,
                  clientId: client.id,
                  place: client.fullAddress,
                );
                if (p != null && mounted) await open(ProtocolEditor(app, p));
              },
            ),
        ],
      ),
      header('Rozdzielnice'),
      if (app.boards.ofClient(client.id).isEmpty)
        empty('Jeszcze nie ma opisanej rozdzielnicy.'),
      for (final b in app.boards.ofClient(client.id))
        Card(
          child: ListTile(
            leading: const Icon(Icons.electrical_services),
            title: Text(b.name),
            subtitle: Text(
              'obwody: ${b.devices.where((d) => d.isCircuit).length}',
            ),
            onTap: () => open(BoardScreen(app, client, b)),
          ),
        ),
      // na szerokim ekranie protokoły są w tabeli historii
      if (!wide) header('Protokoły'),
      if (!wide && protocols.isEmpty) empty('Jeszcze nie było pomiarów.'),
      for (final p in wide ? const <Never>[] : protocols)
        Card(
          child: ListTile(
            leading: Icon(
              verdictIcon(p.verdict),
              color: verdictColor(p.verdict),
            ),
            title: Text('${formatDay(p.createdAt)}  ${p.title}'.trimRight()),
            subtitle: Text(
              [
                if (p.number.isNotEmpty) 'Prot ${p.number}',
                p.verdict.label,
                if (p.nextDate.isNotEmpty) 'następne: ${p.nextDate}',
              ].join(' · '),
            ),
            onTap: () =>
                open(ProtocolEditor(app, app.protocols.byId(p.id) ?? p)),
          ),
        ),
    ];
  }
}
