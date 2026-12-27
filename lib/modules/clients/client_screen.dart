import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../boards/board_screen.dart';
import '../boards/boards.dart';
import '../jobs/job_editor.dart';
import '../jobs/job_list.dart';
import '../jobs/jobs.dart';
import '../payments/payments_section.dart';
import '../photos/photos.dart';
import '../photos/photos_screen.dart';
import '../protocols/protocol_editor.dart';
import '../protocols/protocols_screen.dart';
import '../protocols/reminders.dart';
import '../quotes/quote_editor.dart';
import '../quotes/quotes.dart';
import '../shopping/shopping.dart';
import '../shopping/shopping_screen.dart';
import '../stock/reservations.dart';
import 'clients.dart';
import 'clients_screen.dart';
import 'contact.dart';
import 'visits.dart';

String formatDay(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year}';
}

DateTime _dayOf(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return DateTime(d.year, d.month, d.day);
}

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

  Widget trash(String question, VoidCallback delete) => IconButton(
    icon: const Icon(Icons.delete_outline),
    tooltip: 'Usuń',
    onPressed: () async {
      if (!await confirm(context, question)) return;
      delete();
      if (mounted) setState(() {});
    },
  );

  Widget header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget empty(String text) =>
      Padding(padding: const EdgeInsets.all(4), child: Text(text));

  Future<void> editVisit([Visit? visit]) async {
    final result = await showDialog<(DateTime, String)>(
      context: context,
      builder: (_) => _VisitDialog(
        _dayOf(visit?.day ?? DateTime.now().millisecondsSinceEpoch),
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

  Widget thumbnail(Photo ph) => PhotoThumbnail(
    widget.app,
    ph,
    onClosed: () {
      if (mounted) setState(() {});
    },
  );

  /// Dni z opisem pracy lub zdjęciami, od najnowszych.
  List<Widget> works() {
    final visits = <DateTime, List<Visit>>{};
    for (final v in widget.app.visits.ofClient(client.id)) {
      visits.putIfAbsent(_dayOf(v.day), () => []).add(v);
    }
    final photos = <DateTime, List<Photo>>{};
    for (final ph in widget.app.photos.ofClient(client.id)) {
      photos.putIfAbsent(_dayOf(ph.createdAt), () => []).add(ph);
    }
    final days = {...visits.keys, ...photos.keys}.toList()
      ..sort((a, b) => b.compareTo(a));
    if (days.isEmpty) return [empty('Brak opisów i zdjęć.')];
    return [
      for (final day in days)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDay(day.millisecondsSinceEpoch),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final v in visits[day] ?? <Visit>[])
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(v.text),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Edytuj opis',
                        onPressed: () => editVisit(v),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Usuń opis',
                        onPressed: () async {
                          if (!await confirm(context, 'Usunąć ten opis?')) {
                            return;
                          }
                          widget.app.visits.delete(v);
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                if (photos[day] != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [for (final ph in photos[day]!) thumbnail(ph)],
                  ),
                ],
              ],
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final protocols = app.protocols
        .all()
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
      if (client.address.isNotEmpty) Text(client.address),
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
      header('Wyceny'),
      if (quotes.isEmpty) empty('Jeszcze nie było wycen.'),
      for (final q in quotes)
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
            trailing: trash('Usunąć tę wycenę?', () => app.quotes.delete(q.id)),
          ),
        ),
      header('Prace i zdjęcia'),
      ...works(),
    ];
    final installTab = <Widget>[
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.electrical_services),
            label: const Text('Nowa rozdzielnica'),
            onPressed: newBoard,
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Nowy protokół'),
            onPressed: () => open(
              ProtocolEditor(
                app,
                blankProtocol(app)
                  ..clientId = client.id
                  ..place = client.address,
              ),
            ),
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
            trailing: trash(
              'Usunąć rozdzielnicę ${b.name}?',
              () => app.boards.delete(b.id),
            ),
          ),
        ),
      header('Protokoły'),
      if (protocols.isEmpty) empty('Jeszcze nie było pomiarów.'),
      for (final p in protocols)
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
            onTap: () => open(ProtocolEditor(app, p)),
            trailing: trash(
              'Usunąć ten protokół?',
              () => app.protocols.delete(p.id),
            ),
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
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    Widget column(List<Widget> children) =>
        ListView(padding: const EdgeInsets.all(12), children: children);
    return Scaffold(
      appBar: AppBar(
        title: Text(client.name),
        actions: [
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
              width: 1200,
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
      bottomNavigationBar: app.sync.role == 'viewer'
          ? null
          : ActionBar([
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
              BarAction('Zdjęcia', () async {
                await openPhotos(context, app, client);
                if (mounted) setState(() {});
              }),
            ]),
    );
  }
}

class _VisitDialog extends StatefulWidget {
  const _VisitDialog(this.day, this.text);
  final DateTime day;
  final String text;
  @override
  State<_VisitDialog> createState() => _VisitDialogState();
}

class _VisitDialogState extends State<_VisitDialog> {
  late DateTime day = widget.day;
  late final text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Opis pracy'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text(formatDay(day.millisecondsSinceEpoch)),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: day,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null && mounted) setState(() => day = picked);
            },
          ),
          TextField(
            controller: text,
            autofocus: true,
            minLines: 4,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Co zostało zrobione'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Anuluj'),
      ),
      FilledButton(
        onPressed: () {
          final t = text.text.trim();
          if (t.isNotEmpty) Navigator.pop(context, (day, t));
        },
        child: const Text('Zapisz'),
      ),
    ],
  );
}
