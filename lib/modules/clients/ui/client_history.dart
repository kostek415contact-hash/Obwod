part of 'client_screen.dart';

/// Historia klienta: zlecenia, wyceny, protokoły i prace ze zdjęciami.
extension _History on _ClientScreenState {
  List<Work> works(List<Protocol> protocols, List<Quote> quotes) {
    final app = widget.app;
    return <Work>[
      for (final q in quotes)
        (
          day: q.createdAt,
          what: q.title.isEmpty ? 'Wycena' : q.title,
          state: q.draft
              ? 'szkic'
              : seesMoney(app) && app.payments.paid(q.id) > 0
              ? balance(q.gross, app.payments.paid(q.id))
              : 'wycena',
          amount: formatMoney(q.gross),
          open: () => open(QuoteEditor(app, q)),
          delete: () =>
              askDelete('Usunąć tę wycenę?', () => app.quotes.delete(q.id)),
        ),
      for (final p in protocols)
        (
          day: p.createdAt,
          what: [
            'Protokół',
            p.number,
            p.title,
          ].where((s) => s.isNotEmpty).join(' '),
          state: [
            p.verdict.label,
            if (p.nextDate.isNotEmpty) 'następne: ${p.nextDate}',
          ].join(' · '),
          amount: '',
          open: () => open(ProtocolEditor(app, app.protocols.byId(p.id) ?? p)),
          delete: () => askDelete(
            'Usunąć ten protokół?',
            () => app.protocols.delete(p.id),
          ),
        ),
    ];
  }

  List<Widget> historyTab(
    List<Protocol> protocols,
    List<Quote> quotes, {
    required bool wide,
  }) {
    final app = widget.app;
    final jobs = visibleJobs(app)
        .where((j) => j.clientId == client.id)
        .toList()
        .reversed;
    final all = works(protocols, quotes);
    return <Widget>[
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.edit_note),
        label: const Text('Opis pracy'),
        onPressed: editVisit,
      ),
      if (jobs.isNotEmpty) header('Zlecenia'),
      for (final j in jobs) JobTile(app, j, showDay: true, onChanged: refresh),
      header(wide ? 'Historia' : 'Wyceny'),
      if (wide && all.isNotEmpty) HistoryTable(all, date: formatDay),
      if (wide && all.isEmpty) empty('Jeszcze nie było prac.'),
      if (!wide && quotes.isEmpty) empty('Jeszcze nie było wycen.'),
      for (final q in wide ? const <Quote>[] : quotes)
        Card(
          child: ListTile(
            leading: const Icon(Icons.request_quote_outlined),
            title: Text('${formatDay(q.createdAt)}  ${q.title}'.trimRight()),
            subtitle: Text(
              [
                '${formatMoney(q.gross)} brutto${q.draft ? ' · szkic' : ''}',
                if (seesMoney(app) && app.payments.paid(q.id) > 0)
                  balance(q.gross, app.payments.paid(q.id)),
              ].join('\n'),
            ),
            onTap: () => open(QuoteEditor(app, q)),
          ),
        ),
      header('Prace i zdjęcia'),
      ClientWorks(app, client.id, onEdit: editVisit, onChanged: refresh),
    ];
  }
}
