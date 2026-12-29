import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/protocols/data/costing.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/quotes/ui/quote_editor.dart';

/// Wycena wykonanych pomiarów: ilości z protokołu, ceny z cennika.
class CostingScreen extends StatefulWidget {
  const CostingScreen(this.app, this.protocol, {super.key});
  final AppData app;
  final Protocol protocol;

  @override
  State<CostingScreen> createState() => _CostingScreenState();
}

class _Line {
  _Line(this.work, this.item)
    : qty = TextEditingController(text: '${work.count}'),
      price = TextEditingController(text: item == null ? '' : _zl(item.price));
  final Work work;
  PriceItem? item;
  final TextEditingController qty, price;

  int get count => parseQty(qty.text) ?? 0;
  int? get money => parseMoney(price.text);
  int get value => ((money ?? 0) * count / 1000).round();

  static String _zl(int gr) =>
      '${gr ~/ 100},${(gr % 100).toString().padLeft(2, '0')}';
  void pick(PriceItem i) {
    item = i;
    price.text = _zl(i.price);
  }
}

class _CostingScreenState extends State<CostingScreen> {
  late final List<PriceItem> labor = [
    for (final i in widget.app.prices.all())
      if (i.kind == ItemKind.labor) i,
  ];
  late final List<_Line> lines = [
    for (final w in [...measuredWorks(widget.protocol), paperwork])
      _Line(w, remembered(w)),
  ];

  /// Pozycja cennika wybrana poprzednio albo o tej samej nazwie.
  PriceItem? remembered(Work w) {
    final id = widget.app.settings.get('costing.${w.key}');
    return labor.where((i) => i.id == id).firstOrNull ??
        labor.where((i) => fold(i.name) == fold(w.name)).firstOrNull;
  }

  /// Cennik zmienia właściciel; na serwerze pilnują tego uprawnienia.
  bool get savesPrices =>
      !widget.app.sync.loggedIn || widget.app.sync.role == 'owner';

  @override
  void dispose() {
    for (final l in lines) {
      l.qty.dispose();
      l.price.dispose();
    }
    super.dispose();
  }

  Future<void> choose(_Line line) async {
    final item = await showModalBottomSheet<PriceItem>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView(
        children: [
          for (final i in labor)
            ListTile(
              title: Text(i.name),
              trailing: Text('${formatMoney(i.price)} / ${i.unit}'),
              onTap: () => Navigator.pop(context, i),
            ),
        ],
      ),
    );
    if (item == null || !mounted) return;
    setState(() => line.pick(item));
    widget.app.settings.set('costing.${line.work.key}', item.id);
  }

  Future<void> create() async {
    final p = widget.protocol;
    final used = [
      for (final l in lines)
        if (l.count > 0 && l.money != null) l,
    ];
    final empty = lines.where((l) => l.count > 0 && l.money == null).length;
    final messenger = ScaffoldMessenger.of(context);
    if (used.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Wpisz przynajmniej jedną cenę.')),
      );
      return;
    }
    if (empty > 0 &&
        !await confirm(context, 'Pominąć pozycje bez ceny: $empty?')) {
      return;
    }
    if (!mounted) return;
    final number = p.number.isEmpty ? '' : ' nr ${p.number}';
    final title = 'Pomiary, protokół$number';
    final again = widget.app.quotes.all().any(
      (q) => q.clientId == p.clientId && q.title == title,
    );
    if (again &&
        !await confirm(context, 'Jest już wycena „$title”. Utworzyć drugą?')) {
      return;
    }
    if (!mounted) return;
    // nowe ceny trafiają do cennika; istniejących tu nie zmieniamy
    if (savesPrices) {
      for (final l in used) {
        if (l.item != null) continue;
        final item = PriceItem(
          name: l.work.name,
          unit: l.work.unit,
          price: l.money!,
        );
        widget.app.prices.save(item);
        widget.app.settings.set('costing.${l.work.key}', item.id);
      }
    }
    final quote = Quote(
      clientId: p.clientId,
      title: title,
      // wycena pracownika czeka na zatwierdzenie
      draft: !widget.app.access.can('quote.full'),
      lines: [
        for (final l in used)
          QuoteLine(
            kind: ItemKind.labor,
            name: l.item?.name ?? l.work.name,
            unit: l.item?.unit ?? l.work.unit,
            price: l.money!,
            qty: l.count,
          ),
      ],
    );
    widget.app.quotes.save(quote);
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (_) => QuoteEditor(widget.app, quote)),
    );
  }

  Widget number(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: decimalInput,
    decoration: InputDecoration(
      labelText: label,
      isDense: true,
      border: const OutlineInputBorder(),
    ),
    onChanged: (_) => setState(() {}),
  );

  /// Na szerokim ekranie pozycje w tabeli, a suma obok.
  Widget wide(int total) {
    Widget head(String text) => Padding(
      padding: const EdgeInsets.all(10),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
    Widget pad(Widget child) =>
        Padding(padding: const EdgeInsets.all(6), child: child);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Card(
              child: Table(
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                columnWidths: const {
                  1: FixedColumnWidth(130),
                  2: FixedColumnWidth(150),
                  3: FixedColumnWidth(130),
                  4: FixedColumnWidth(56),
                },
                children: [
                  TableRow(
                    children: [
                      head('Pozycja'),
                      head('Ilość'),
                      head('Cena netto [zł]'),
                      head('Razem'),
                      const SizedBox.shrink(),
                    ],
                  ),
                  for (final l in lines)
                    TableRow(
                      children: [
                        head(l.item?.name ?? l.work.name),
                        pad(number(l.qty, l.work.unit)),
                        pad(number(l.price, 'Cena')),
                        head(formatMoney(l.value)),
                        labor.isEmpty
                            ? const SizedBox.shrink()
                            : IconButton(
                                onPressed: () => choose(l),
                                icon: const Icon(Icons.sell_outlined),
                                tooltip: 'Z cennika: ${l.work.name}',
                              ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 320,
            child: Section('Razem netto', [
              Text(
                formatMoney(total),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),
              const Text(
                'Ilości policzone z wpisanych wyników, można je poprawić; 0 '
                'pomija pozycję. Nowe ceny zapamiętają się w cenniku. VAT i '
                'rabat ustawisz w wycenie.',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: create,
                child: const Text('Utwórz wycenę'),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = lines.fold(0, (s, l) => s + l.value);
    if (MediaQuery.sizeOf(context).width >= railFrom) {
      return Scaffold(
        appBar: AppBar(title: const Text('Wycena pomiarów')),
        body: wide(total),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Wycena pomiarów')),
      bottomNavigationBar: ActionBar(
        [BarAction('Utwórz wycenę', create, accent: true)],
        header: Text(
          'Razem netto: ${formatMoney(total)}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Text(
            'Ilości policzone z wpisanych wyników, można je poprawić; 0 pomija '
            'pozycję. Nowe ceny zapamiętają się w cenniku.',
          ),
          for (final l in lines)
            Card(
              margin: const EdgeInsets.only(top: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.item?.name ?? l.work.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: number(l.qty, 'Ilość [${l.work.unit}]'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: number(l.price, 'Cena netto [zł]')),
                        if (labor.isNotEmpty)
                          IconButton(
                            onPressed: () => choose(l),
                            icon: const Icon(Icons.sell_outlined),
                            tooltip: 'Z cennika: ${l.work.name}',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
