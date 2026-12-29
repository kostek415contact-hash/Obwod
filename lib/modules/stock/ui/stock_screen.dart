import 'package:flutter/material.dart';

import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/purchases/ui/purchase_screen.dart';
import 'package:obwod/modules/stock/data/reservations.dart';
import 'package:obwod/modules/stock/data/stock.dart';

/// Stany materiałów z cennika.
class StockScreen extends StatefulWidget {
  const StockScreen(this.app, {super.key});
  final AppData app;
  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  String query = '';
  bool onlyKept = false, onlyMissing = false;

  Future<void> open(PriceItem item, {int pack = 1}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StockItemScreen(widget.app, item, pack: pack),
      ),
    );
    if (mounted) setState(() {});
  }

  /// Poniżej minimum albo zarezerwowane więcej, niż jest.
  bool low(PriceItem i, Level level) => level.available < (i.minQty ?? 0);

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
        .where((i) => !onlyMissing || low(i, levelOf(moves[i.id] ?? [])))
        .toList();
    final wide = MediaQuery.sizeOf(context).width >= tableFrom;
    final columns = [
      column('Materiał', flex: 3),
      column('Stan', width: 110),
      column('Zarezerwowane', width: 150),
      column('Wolne', width: 110),
      column('Minimum', width: 110),
      column('Jedn.', width: 70),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Magazyn'),
        actions: [
          if (widget.app.sync.role != 'viewer' && !widget.app.sync.isWorker)
            TextButton.icon(
              icon: const Icon(Icons.receipt_long),
              label: const Text('Paragon / faktura'),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PurchaseScreen(widget.app),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
      body: Column(
        children: [
          SearchField(
            hint: 'Nazwa lub kod…',
            onChanged: (v) => setState(() => query = v),
            onCode: (code) {
              final found = findCode(materials, code);
              if (found != null) open(found.item, pack: found.pack);
              return found != null;
            },
          ),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Tylko na stanie'),
                selected: onlyKept,
                onSelected: (v) => setState(() => onlyKept = v),
              ),
              FilterChip(
                label: const Text('Do kupienia'),
                selected: onlyMissing,
                onSelected: (v) => setState(() => onlyMissing = v),
              ),
            ],
          ),
          Expanded(
            child: materials.isEmpty
                ? const Center(
                    child: Text('Dodaj materiały w zakładce Cennik.'),
                  )
                : AppearList(
                    header: [if (wide) TableLine(columns)],
                    count: rows.length,
                    item: (context, n) {
                      final i = rows[n];
                      if (wide) {
                        final level = levelOf(moves[i.id] ?? []);
                        return TableLine(
                          columns,
                          onTap: () => open(i),
                          end: low(i, level)
                              ? Icon(
                                  Icons.warning_amber,
                                  color: Theme.of(context).colorScheme.error,
                                )
                              : null,
                          cells: [
                            Text(i.name),
                            Text(formatQty(level.stock)),
                            Text(
                              level.reserved > 0
                                  ? formatQty(level.reserved)
                                  : '—',
                              style: level.reserved > 0
                                  ? const TextStyle(fontWeight: FontWeight.bold)
                                  : null,
                            ),
                            Text(formatQty(level.available)),
                            Text(i.minQty == null ? '—' : formatQty(i.minQty!)),
                            Text(i.unit),
                          ],
                        );
                      }
                      return ListTile(
                        title: Text(i.name),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [
                                levelOf(moves[i.id] ?? []).describe(i.unit),
                                if (i.minQty != null)
                                  'minimum ${formatQty(i.minQty!)}',
                              ].join(' · '),
                            ),
                            if (levelOf(moves[i.id] ?? []).reserved > 0)
                              Chip(
                                avatar: const Icon(Icons.bookmark_added),
                                label: Text(
                                  'Zarezerwowane '
                                  '${formatQty(levelOf(moves[i.id]!).reserved)} '
                                  '${i.unit}',
                                ),
                              ),
                          ],
                        ),
                        trailing: low(i, levelOf(moves[i.id] ?? []))
                            ? Icon(
                                Icons.warning_amber,
                                color: Theme.of(context).colorScheme.error,
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: () => open(i),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Jeden materiał: stan, ruchy i historia.
class StockItemScreen extends StatefulWidget {
  const StockItemScreen(this.app, this.item, {super.key, this.pack = 1});

  /// Ile sztuk ma opakowanie, którego kod zeskanowano.
  final int pack;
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
      {
        'Ilość (${item.unit})': !zero && widget.pack > 1
            ? '${widget.pack}'
            : '',
      },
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

  Future<void> setMinimum() async {
    final v = await askFields(
      context,
      'Ile ma być w magazynie',
      {
        'Minimum (${item.unit}), puste = bez limitu': item.minQty == null
            ? ''
            : formatQty(item.minQty!),
      },
      validate: (v) =>
          v[0].isEmpty || (parseQty(v[0]) ?? -1) >= 0 ? null : 'Podaj ilość.',
    );
    if (v == null || !mounted) return;
    final qty = parseQty(v[0]) ?? 0;
    setState(() {
      item.minQty = qty > 0 ? qty : null;
      widget.app.prices.save(item);
    });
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
                    if (!widget.app.sync.isWorker)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.warning_amber),
                        label: Text(
                          item.minQty == null
                              ? 'Ustaw minimum'
                              : 'Minimum: ${formatQty(item.minQty!)}',
                        ),
                        onPressed: setMinimum,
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
