import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/units.dart';
import '../../core/widgets.dart';
import '../clients/client_picker.dart';
import '../pricelist/codes.dart';
import '../pricelist/pricelist.dart';
import '../stock/restock.dart';
import '../stock/stock.dart';
import '../stock/stock_screen.dart';
import 'shopping.dart';

class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen(this.app, {super.key, this.client});
  final AppData app;

  /// Lista otwierana na start; null to ogólna.
  final String? client;
  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  /// null: lista ogólna.
  late String? client = widget.client;

  ShoppingRepo get repo => widget.app.shopping;
  String name(String? id) =>
      id == null ? 'Ogólna' : widget.app.clients.byId(id)?.name ?? 'Klient';
  void change(VoidCallback f) => setState(f);

  Future<void> chooseClient() async {
    final picked = (await pickClient(context, widget.app))?.client;
    if (picked != null && mounted) change(() => client = picked.id);
  }

  Future<void> edit(ShopItem? item) async {
    final v = await askFields(
      context,
      item == null ? 'Dodaj ręcznie' : 'Zmień pozycję',
      {
        'Nazwa': item?.name ?? '',
        'Ilość': item == null ? '1' : formatQty(item.qty),
        'Jednostka': item?.unit ?? 'szt.',
      },
      choices: const {2: units},
      validate: (v) {
        if (v[0].isEmpty) return 'Podaj nazwę.';
        if ((parseQty(v[1]) ?? 0) <= 0) return 'Podaj ilość większą od zera.';
        return null;
      },
    );
    if (v == null || !mounted) return;
    final unit = v[2].isEmpty ? 'szt.' : v[2];
    change(() {
      if (item == null) {
        repo.add(
          ShopItem(
            clientId: client,
            name: v[0],
            qty: parseQty(v[1])!,
            unit: unit,
          ),
        );
      } else {
        repo.save(
          item
            ..name = v[0]
            ..qty = parseQty(v[1])!
            ..unit = unit,
        );
      }
    });
  }

  Future<void> fromPriceList() async {
    final items = widget.app.prices
        .all()
        .where((i) => i.kind == ItemKind.material)
        .toList();
    var query = '';
    final levels = stockLevels(widget.app);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          void add(PriceItem i) => setSheet(
            () => repo.add(
              ShopItem(clientId: client, name: i.name, unit: i.unit),
            ),
          );
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
            child: Column(
              children: [
                SearchField(
                  hint: 'Nazwa lub kod…',
                  onChanged: (v) => setSheet(() => query = v),
                  onCode: (code) {
                    final found = findCode(items, code);
                    if (found != null) {
                      // kod kartonu dodaje całe opakowanie
                      setSheet(
                        () => repo.add(
                          ShopItem(
                            clientId: client,
                            name: found.item.name,
                            unit: found.item.unit,
                            qty: found.pack * 1000,
                          ),
                        ),
                      );
                    }
                    return found != null;
                  },
                ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('W cenniku nie ma jeszcze materiałów.'),
                  ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final i in items)
                        if (matches('${i.name} ${i.code}', query))
                          ListTile(
                            title: Text(i.name),
                            subtitle: Text(onStock(i, levels)),
                            onTap: () => add(i),
                            trailing: QtyStepper(
                              qty: repo.quantity(client, i.name, i.unit),
                              onPlus: () => add(i),
                              onMinus: () => setSheet(
                                () => repo.takeOne(client, i.name, i.unit),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Gotowe'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (mounted) setState(() {});
  }

  String onStock(PriceItem item, Map<String, Level> levels) {
    final level = levels[item.id] ?? Level();
    return 'na stanie ${formatQty(level.stock)} ${item.unit}'
        '${level.reserved > 0 ? ' (wolne ${formatQty(level.available)})' : ''}';
  }

  void addMissing(Iterable<Shortage> missing) => change(() {
    for (final s in missing) {
      repo.add(ShopItem(name: s.item.name, unit: s.item.unit, qty: s.missing));
    }
  });

  Widget warning(List<Shortage> missing) => Card(
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
    color: Theme.of(context).colorScheme.errorContainer,
    child: ExpansionTile(
      leading: const Icon(Icons.warning_amber),
      title: Text('Trzeba dokupić: ${missing.length}'),
      shape: const Border(),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final s in missing)
                ListTile(
                  title: Text(s.item.name),
                  subtitle: Text(
                    'brakuje ${formatQty(s.missing)} ${s.item.unit} · '
                    'wolne ${formatQty(s.level.available)}'
                    '${s.item.minQty == null ? '' : ' · minimum ${formatQty(s.item.minQty!)}'}',
                  ),
                  trailing: TextButton(
                    onPressed: () => addMissing([s]),
                    child: const Text('Na listę'),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton(
            onPressed: () => addMissing(missing),
            child: const Text('Dodaj wszystko na listę'),
          ),
        ),
      ],
    ),
  );

  /// Chowa kupione; z listy ogólnej można je od razu przyjąć na magazyn.
  Future<void> putAway(List<ShopItem> bought) async {
    if (!await confirm(
      context,
      'Schować kupione pozycje (${bought.length})? Zostaną w historii na '
      'karcie klienta.',
    )) {
      return;
    }
    final materials = widget.app.prices.all();
    final known = [
      for (final i in bought)
        if (i.clientId == null)
          if (materialFor(materials, i.name, i.unit) case final item?)
            (item, i.qty),
    ];
    if (known.isNotEmpty && widget.app.sync.role != 'viewer' && mounted) {
      if (await confirm(context, 'Przyjąć też na magazyn (${known.length})?')) {
        for (final (item, qty) in known) {
          widget.app.stock.add(item, MoveKind.receive, qty);
        }
      }
    }
    for (final i in bought) {
      repo.archive(i);
    }
    if (mounted) setState(() {});
  }

  Future<void> copy(List<ShopItem> rows) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(
      ClipboardData(
        text: [
          'Zakupy: ${name(client)}',
          for (final i in rows)
            if (!i.done) '- ${i.name}: ${formatQty(i.qty)} ${i.unit}',
        ].join('\n'),
      ),
    );
    messenger.showSnackBar(const SnackBar(content: Text('Skopiowano listę.')));
  }

  @override
  Widget build(BuildContext context) {
    final all = repo.all();
    final rows = all.where((i) => i.clientId == client).toList();
    final lists = <String?>{
      null,
      for (final i in all) i.clientId,
      client,
    }.toList();
    final bought = rows.where((i) => i.done).toList();
    final materials = widget.app.prices.all();
    final levels = stockLevels(widget.app);
    final missing = client == null ? shortages(widget.app) : <Shortage>[];
    String describe(ShopItem i) {
      final item = materialFor(materials, i.name, i.unit);
      return [
        '${formatQty(i.qty)} ${i.unit}',
        if (item != null) onStock(item, levels),
      ].join(' · ');
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Zakupy'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.warehouse_outlined),
            label: const Text('Magazyn'),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => StockScreen(widget.app),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: 'Kopiuj listę',
            onPressed: rows.any((i) => !i.done) ? () => copy(rows) : null,
          ),
          IconButton(
            icon: const Icon(Icons.remove_done),
            tooltip: 'Kupione przenieś do historii',
            onPressed: bought.isEmpty ? null : () => putAway(bought),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final id in lists)
                  ChoiceChip(
                    label: Text(name(id)),
                    selected: client == id,
                    onSelected: (_) => change(() => client = id),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add),
                  label: const Text('Klient'),
                  onPressed: chooseClient,
                ),
              ],
            ),
          ),
          if (missing.isNotEmpty) warning(missing),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('Lista jest pusta.'))
                : ListView(
                    children: [
                      for (final i in rows)
                        ListTile(
                          leading: Checkbox(
                            value: i.done,
                            onChanged: (v) =>
                                change(() => repo.save(i..done = v!)),
                          ),
                          title: Text(
                            i.name,
                            style: i.done
                                ? const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                          subtitle: Text(describe(i)),
                          onTap: () => edit(i),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Usuń pozycję',
                            onPressed: () => change(() => repo.delete(i.id)),
                          ),
                        ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => edit(null),
                    child: const Text('Dodaj ręcznie'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: fromPriceList,
                    child: const Text('Z cennika'),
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
