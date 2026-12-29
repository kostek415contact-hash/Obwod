import 'package:flutter/material.dart';

import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/boards/ui/board_screen.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/jobs/ui/job_editor.dart';
import 'package:obwod/modules/jobs/ui/job_list.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';
import 'package:obwod/modules/payments/ui/payments_section.dart';
import 'package:obwod/modules/photos/ui/photos_screen.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';
import 'package:obwod/modules/protocols/ui/new_protocol.dart';
import 'package:obwod/modules/quotes/ui/quote_editor.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/shopping/data/shopping.dart';
import 'package:obwod/modules/shopping/ui/shopping_screen.dart';
import 'package:obwod/modules/stock/data/reservations.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/clients/ui/client_dialog.dart';
import 'package:obwod/modules/clients/ui/contact.dart';
import 'package:obwod/modules/clients/ui/visit_dialog.dart';
import 'package:obwod/modules/clients/data/visits.dart';
import 'package:obwod/modules/clients/ui/client_works.dart';
import 'package:obwod/modules/clients/ui/history_table.dart';

/// Karta klienta: przejścia do jego dokumentów i to, co już było robione.
class ClientScreen extends StatefulWidget {
  const ClientScreen(this.app, this.client, {super.key});
  final AppData app;
  final Client client;
  @override
  State<ClientScreen> createState() => _ClientScreenState();
}

class _ClientScreenState extends State<ClientScreen> {
  Client get client => widget.client;

  /// Zakładka na telefonie.
  int tab = 0;

  Future<void> open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) setState(() {});
  }

  Future<void> newBoard() async {
    final name = await askBoardName(context, widget.app, client.id);
    if (name == null || !mounted) return;
    final board = Board(clientId: client.id, name: name);
    widget.app.boards.save(board);
    await open(BoardScreen(widget.app, client, board));
  }

  Future<void> askDelete(String question, VoidCallback delete) async {
    if (!await confirm(context, question)) return;
    delete();
    if (mounted) setState(() {});
  }

  Widget header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget empty(String text) =>
      Padding(padding: const EdgeInsets.all(4), child: Text(text));

  Future<void> editVisit([Visit? visit]) async {
    final result = await showSheet<(DateTime, String)>(
      context,
      (_) => VisitDialog(
        dayOf(visit?.day ?? DateTime.now().millisecondsSinceEpoch),
        visit?.text ?? '',
      ),
    );
    if (result == null || !mounted) return;
    final v =
        visit ??
        Visit(clientId: client.id, day: result.$1.millisecondsSinceEpoch);
    widget.app.visits.save(
      v
        ..day = result.$1.millisecondsSinceEpoch
        ..text = result.$2,
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final protocols = app.protocols
        .peek()
        .where((p) => p.clientId == client.id)
        .toList();
    final quotes = app.quotes
        .all()
        .where((q) => q.clientId == client.id)
        .toList();
    final toBuy = app.shopping
        .all()
        .where((i) => i.clientId == client.id && !i.done)
        .length;
    // historia zakupów pogrupowana po dniach, od najnowszych
    final history = <String, List<ShopItem>>{};
    for (final i in app.shopping.history(client.id)) {
      final day = i.doneAt == null ? 'bez daty' : formatDay(i.doneAt!);
      history.putIfAbsent(day, () => []).add(i);
    }
    final jobs = visibleJobs(app)
        .where((j) => j.clientId == client.id)
        .toList()
        .reversed;
    final stock = app.stock.all().where((m) => m.clientId == client.id);
    // co trzeba wiedzieć od razu
    final open_ = [
      for (final q in quotes)
        if (q.signed != null || app.payments.paid(q.id) > 0)
          if (q.gross > app.payments.paid(q.id))
            q.gross - app.payments.paid(q.id),
    ].fold(0, (a, b) => a + b);
    final next = reminders(protocols, ahead: 3650).firstOrNull;
    final head = <Widget>[
      if (client.fullAddress.isNotEmpty) Text(client.fullAddress),
      if (client.email.isNotEmpty) SelectableText(client.email),
      if (client.notes.isNotEmpty) Text('Uwagi: ${client.notes}'),
      if (client.phone.isNotEmpty) SelectableText(client.phone),
      ContactButtons(client),
      const SizedBox(height: 8),
      Row(
        children: [
          if (seesMoney(app))
            Expanded(child: StatTile('Do zapłaty', formatMoney(open_))),
          Expanded(child: StatTile('Wyceny', '${quotes.length}')),
          Expanded(child: StatTile('Przegląd', next?.label ?? 'brak')),
        ],
      ),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final works = <Work>[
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
    final historyTab = <Widget>[
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.edit_note),
        label: const Text('Opis pracy'),
        onPressed: editVisit,
      ),
      if (jobs.isNotEmpty) header('Zlecenia'),
      for (final j in jobs)
        JobTile(
          app,
          j,
          showDay: true,
          onChanged: () {
            if (mounted) setState(() {});
          },
        ),
      header(wide ? 'Historia' : 'Wyceny'),
      if (wide && works.isNotEmpty) HistoryTable(works, date: formatDay),
      if (wide && works.isEmpty) empty('Jeszcze nie było prac.'),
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
      ClientWorks(
        app,
        client.id,
        onEdit: editVisit,
        onChanged: () {
          if (mounted) setState(() {});
        },
      ),
    ];
    final installTab = <Widget>[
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
    final materialTab = <Widget>[
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.shopping_cart_outlined),
        label: Text(toBuy > 0 ? 'Zakupy ($toBuy)' : 'Zakupy'),
        onPressed: () => open(ShoppingScreen(app, client: client.id)),
      ),
      Reservations(
        app,
        clientId: client.id,
        onChanged: () {
          if (mounted) setState(() {});
        },
      ),
      if (stock.isNotEmpty) header('Z magazynu'),
      for (final m in stock)
        ListTile(
          dense: true,
          title: Text(m.name),
          subtitle: Text('${m.kind.label} · ${formatDay(m.day)}'),
          trailing: Text('${formatQty(m.qty)} ${m.unit}'),
        ),
      header('Kupione materiały'),
      if (history.isEmpty) empty('Jeszcze nic nie odhaczono.'),
      for (final day in history.entries)
        ExpansionTile(
          title: Text(day.key),
          subtitle: Text('Pozycji: ${day.value.length}'),
          children: [
            for (final i in day.value)
              ListTile(
                dense: true,
                title: Text(i.name),
                trailing: Text('${formatQty(i.qty)} ${i.unit}'),
              ),
          ],
        ),
    ];
    Widget column(List<Widget> children) =>
        ListView(padding: const EdgeInsets.all(12), children: children);
    return Scaffold(
      appBar: AppBar(
        title: Text(client.title),
        actions: [
          if (app.access.deletes('client'))
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Usuń klienta',
              onPressed: () async {
                if (!await confirm(
                  context,
                  'Usunąć klienta ${client.title}? Wyceny i protokoły '
                  'zostaną jako „Bez klienta”, a zdjęć i opisów '
                  'prac nie będzie już widać.',
                )) {
                  return;
                }
                app.clients.delete(client.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edytuj klienta',
            onPressed: () async {
              await editClient(context, app, client);
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      body: wide
          ? Narrow(
              width: 1600,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: column([...head, ...historyTab])),
                  Expanded(
                    flex: 2,
                    child: column([...installTab, ...materialTab]),
                  ),
                ],
              ),
            )
          : Narrow(
              child: column([
                ...head,
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Historia')),
                    ButtonSegment(value: 1, label: Text('Instalacja')),
                    ButtonSegment(value: 2, label: Text('Materiały')),
                  ],
                  selected: {tab},
                  onSelectionChanged: (v) => setState(() => tab = v.first),
                ),
                ...[historyTab, installTab, materialTab][tab],
              ]),
            ),
      bottomNavigationBar:
          !app.access.edits('quote') &&
              !canPlan(app) &&
              !app.access.edits('client')
          ? null
          : ActionBar([
              if (app.access.edits('quote'))
                BarAction(
                  'Nowa wycena',
                  () => open(QuoteEditor(app, Quote(clientId: client.id))),
                  accent: true,
                ),
              if (canPlan(app))
                BarAction(
                  'Nowe zlecenie',
                  () => open(
                    JobEditor(
                      app,
                      Job(clientId: client.id, day: dayStart(DateTime.now())),
                    ),
                  ),
                ),
              if (app.access.edits('client'))
                BarAction('Zdjęcia', () async {
                  await openPhotos(context, app, client);
                  if (mounted) setState(() {});
                }),
            ]),
    );
  }
}
