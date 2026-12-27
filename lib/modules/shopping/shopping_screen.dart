import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/units.dart';
import '../../core/widgets.dart';
import '../clients/clients.dart';
import '../pricelist/pricelist.dart';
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

  Future<void> pickClient() async {
    final picked = await showDialog<Client>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Lista dla klienta'),
        children: [
          if (widget.app.clients.all().isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text('Najpierw dodaj klienta w zakładce Klienci.'),
            ),
          for (final k in widget.app.clients.all())
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, k),
              child: Text(k.name),
            ),
        ],
      ),
    );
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
                    final found = items
                        .where((i) => i.code == code)
                        .firstOrNull;
                    if (found != null) add(found);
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
                            subtitle: Text(i.unit),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zakupy'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: 'Kopiuj listę',
            onPressed: rows.any((i) => !i.done) ? () => copy(rows) : null,
          ),
          IconButton(
            icon: const Icon(Icons.remove_done),
            tooltip: 'Kupione przenieś do historii',
            onPressed: bought.isEmpty
                ? null
                : () async {
                    if (!await confirm(
                      context,
                      'Schować kupione pozycje (${bought.length})? Zostaną w '
                      'historii na karcie klienta.',
                    )) {
                      return;
                    }
                    for (final i in bought) {
                      repo.archive(i);
                    }
                    if (mounted) setState(() {});
                  },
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
                  onPressed: pickClient,
                ),
              ],
            ),
          ),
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
                          subtitle: Text('${formatQty(i.qty)} ${i.unit}'),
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
