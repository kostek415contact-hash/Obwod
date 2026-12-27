import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../clients/client_picker.dart';
import '../clients/client_screen.dart';
import '../pricelist/pricelist.dart';
import 'reservations.dart';
import 'stock.dart';

/// Stany materiałów z cennika.
class StockScreen extends StatefulWidget {
  const StockScreen(this.app, {super.key});
  final AppData app;
  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  String query = '';
  bool onlyKept = false;

  Future<void> open(PriceItem item) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StockItemScreen(widget.app, item),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final moves = <String, List<StockMove>>{};
    for (final m in widget.app.stock.all()) {
      moves.putIfAbsent(m.itemId, () => []).add(m);
    }
    final materials = widget.app.prices
        .all()
        .where((i) => i.kind == ItemKind.material)
        .toList();
    final rows = materials
        .where((i) => matches('${i.name} ${i.code}', query))
        .where((i) => !onlyKept || levelOf(moves[i.id] ?? []).stock != 0)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Magazyn')),
      body: Column(
        children: [
          SearchField(
            hint: 'Nazwa lub kod…',
            onChanged: (v) => setState(() => query = v),
            onCode: (code) {
              final found = materials.where((i) => i.code == code).firstOrNull;
              if (found != null) open(found);
              return found != null;
            },
          ),
          FilterChip(
            label: const Text('Tylko na stanie'),
            selected: onlyKept,
            onSelected: (v) => setState(() => onlyKept = v),
          ),
          Expanded(
            child: materials.isEmpty
                ? const Center(
                    child: Text('Dodaj materiały w zakładce Cennik.'),
                  )
                : ListView(
                    children: [
                      for (final i in rows)
                        ListTile(
                          title: Text(i.name),
                          subtitle: Text(
                            levelOf(moves[i.id] ?? []).describe(i.unit),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => open(i),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Jeden materiał: stan, ruchy i historia.
class StockItemScreen extends StatefulWidget {
  const StockItemScreen(this.app, this.item, {super.key});
  final AppData app;
  final PriceItem item;
  @override
  State<StockItemScreen> createState() => _StockItemScreenState();
}

class _StockItemScreenState extends State<StockItemScreen> {
  PriceItem get item => widget.item;
  StockRepo get repo => widget.app.stock;

  Future<int?> askQty(String title, {bool zero = false}) async {
    final v = await askFields(
      context,
      title,
      {'Ilość (${item.unit})': ''},
      validate: (v) {
        final q = parseQty(v[0]);
        return q != null && (q > 0 || zero && q == 0) ? null : 'Podaj ilość.';
      },
    );
    return v == null ? null : parseQty(v[0]);
  }

  Future<void> move(MoveKind kind) async {
    String? clientId;
    if (kind != MoveKind.receive) {
      // wydać można też bez klienta, rezerwacja zawsze jest dla kogoś
      final choice = await pickClient(
        context,
        widget.app,
        allowNone: kind == MoveKind.issue,
      );
      if (choice == null || !mounted) return;
      clientId = choice.client?.id;
    }
    final qty = await askQty(kind.label);
    if (qty == null || !mounted) return;
    if (kind == MoveKind.issue && qty > repo.level(item.id).stock) {
      if (!await confirm(context, 'W magazynie jest mniej. Wydać mimo to?') ||
          !mounted) {
        return;
      }
    }
    setState(() => repo.add(item, kind, qty, clientId: clientId));
  }

  Future<void> count() async {
    final qty = await askQty('Ile jest po przeliczeniu', zero: true);
    if (qty != null && mounted) setState(() => repo.count(item, qty));
  }

  @override
  Widget build(BuildContext context) {
    final moves = repo.ofItem(item.id);
    final edit = widget.app.sync.role != 'viewer';
    return Scaffold(
      appBar: AppBar(title: Text(item.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Text(
                levelOf(moves).describe(item.unit),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (edit)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Przyjmij'),
                      onPressed: () => move(MoveKind.receive),
                    ),
                    FilledButton.icon(
                      icon: const Icon(Icons.remove),
                      label: const Text('Wydaj'),
                      onPressed: () => move(MoveKind.issue),
                    ),
                    OutlinedButton(
                      onPressed: () => move(MoveKind.reserve),
                      child: const Text('Zarezerwuj'),
                    ),
                    OutlinedButton(
                      onPressed: count,
                      child: const Text('Po przeliczeniu'),
                    ),
                  ],
                ),
              Reservations(
                widget.app,
                itemId: item.id,
                onChanged: () => setState(() {}),
              ),
              const Divider(height: 24),
              if (moves.isEmpty) const Text('Jeszcze nie było ruchów.'),
              for (final m in moves)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${m.kind.label}: ${formatQty(m.qty)} ${m.unit}'),
                  subtitle: Text(
                    [
                      formatDay(m.day),
                      widget.app.clients.byId(m.clientId)?.name ?? '',
                      m.note,
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                  trailing: !edit
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Usuń wpis',
                          onPressed: () async {
                            if (!await confirm(context, 'Usunąć ten wpis?')) {
                              return;
                            }
                            repo.delete(m.id);
                            if (mounted) setState(() {});
                          },
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
