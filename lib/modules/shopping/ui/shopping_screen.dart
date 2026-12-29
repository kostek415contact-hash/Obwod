import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/util/units.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/pricelist/ui/catalog_sheet.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/stock/data/restock.dart';
import 'package:obwod/modules/stock/data/stock.dart';
import 'package:obwod/modules/stock/ui/stock_screen.dart';
import 'package:obwod/modules/shopping/data/shopping.dart';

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
      id == null ? 'Ogólna' : widget.app.clients.byId(id)?.title ?? 'Klient';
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

  void discard(ShopItem item) {
    change(() => repo.delete(item.id));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Usunięto: ${item.name}'),
          action: SnackBarAction(
            label: 'Cofnij',
            onPressed: () {
              if (mounted) {
                change(
                  () => repo.add(
                    ShopItem(
                      clientId: item.clientId,
                      name: item.name,
                      qty: item.qty,
                      unit: item.unit,
                      done: item.done,
                    ),
                  ),
                );
              }
            },
          ),
          persist: false,
        ),
      );
  }

  Future<void> fromPriceList() async {
    final items = widget.app.prices
        .all()
        .where((i) => i.kind == ItemKind.material)
        .toList();
    final levels = stockLevels(widget.app);
    await pickFromPriceList(
      context,
      items: items,
      emptyText: 'W cenniku nie ma jeszcze materiałów.',
      subtitle: (i) => onStock(i, levels),
      quantity: (i) => repo.quantity(client, i.name, i.unit),
      // kod kartonu dodaje całe opakowanie
      add: (i, count) => repo.add(
        ShopItem(
          clientId: client,
          name: i.name,
          unit: i.unit,
          qty: count * 1000,
        ),
      ),
      remove: (i) => repo.takeOne(client, i.name, i.unit),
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
    if (known.isNotEmpty && widget.app.access.edits('item') && mounted) {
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

    final wide = MediaQuery.sizeOf(context).width >= tableFrom;
    final columns = [
      column('Kupione', width: 90),
      column('Pozycja', flex: 3),
      column('Ilość', width: 140),
      column('W magazynie', flex: 2),
    ];
    TableLine line(ShopItem i) {
      final item = materialFor(materials, i.name, i.unit);
      return TableLine(
        columns,
        onTap: () => edit(i),
        end: !widget.app.access.edits('shopping')
            ? null
            : IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Usuń pozycję',
                onPressed: () => discard(i),
              ),
        cells: [
          Align(
            alignment: Alignment.centerLeft,
            child: Checkbox(
              value: i.done,
              onChanged: (v) => change(() => repo.save(i..done = v!)),
            ),
          ),
          Text(
            i.name,
            style: i.done
                ? const TextStyle(decoration: TextDecoration.lineThrough)
                : null,
          ),
          Text('${formatQty(i.qty)} ${i.unit}'),
          Text(item == null ? '—' : onStock(item, levels)),
        ],
      );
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
      bottomNavigationBar: ActionBar([
        BarAction('Dodaj ręcznie', () => edit(null)),
        BarAction('Z cennika', fromPriceList, accent: true),
      ]),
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
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Lista jest pusta.'),
                        SizedBox(height: 4),
                        Text('Dodaj pozycję przyciskiem na dole.'),
                      ],
                    ),
                  )
                : ListView(
                    children: [
                      if (wide) ...[
                        TableLine(columns),
                        for (final i in rows) line(i),
                      ],
                      for (final i in wide ? const <ShopItem>[] : rows)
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
                          trailing: !widget.app.access.edits('shopping')
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'Usuń pozycję',
                                  onPressed: () => discard(i),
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
