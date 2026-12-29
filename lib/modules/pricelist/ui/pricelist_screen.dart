import 'package:flutter/material.dart';

import 'package:obwod/modules/scanner/ui/search_field.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/pricelist/data/markup.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/pricelist/ui/item_dialog.dart';
import 'package:obwod/modules/pricelist/ui/price_table.dart';

class PriceListScreen extends StatefulWidget {
  const PriceListScreen(this.app, {super.key});
  final AppData app;
  @override
  State<PriceListScreen> createState() => _PriceListScreenState();
}

class _PriceListScreenState extends State<PriceListScreen> {
  String query = '';
  ItemKind kind = ItemKind.labor;

  Future<void> edit(PriceItem item) async {
    final saved = await showItemDialog(
      context,
      item,
      markup: widget.app.settings.get('markup'),
      deletable:
          widget.app.access.deletes('item') &&
          widget.app.prices.all().any((i) => i.id == item.id),
    );
    if (saved == null) return;
    if (saved == ItemSaved.delete) {
      if (mounted) await remove(item);
      return;
    }
    final buy = item.buyPrice;
    // następny nowy materiał dostanie ten sam narzut
    final markup = markupText(buy, item.price);
    if (item.kind == ItemKind.material && markup.isNotEmpty) {
      widget.app.settings.set('markup', markup);
    }
    widget.app.prices.save(item);
    if (!mounted) return;
    setState(() {});
    if (saved == ItemSaved.next) {
      await edit(PriceItem(kind: item.kind, unit: item.unit));
    }
  }

  /// Zeskanowany kod: otwiera materiał albo zakłada nowy z tym kodem.
  bool openCode(String code) {
    final found = widget.app.prices.byCode(code);
    edit(found ?? PriceItem(kind: ItemKind.material, code: code));
    return true;
  }

  Future<void> import() async {
    final v = await askFields(
      context,
      'Import: ${kind.label}',
      {'Wiersze: nazwa;jednostka;cena': ''},
      lines: 10,
      validate: (v) {
        final r = parseImport(v[0], kind);
        if (r.badLines.isNotEmpty) {
          return 'Błędne wiersze: ${r.badLines.take(10).join(', ')}';
        }
        return r.items.isEmpty ? 'Wklej przynajmniej jeden wiersz.' : null;
      },
    );
    if (v == null) return;
    for (final i in parseImport(v[0], kind).items) {
      widget.app.prices.save(i);
    }
    if (mounted) setState(() {});
  }

  Future<void> changePercent() async {
    double? parse(String s) {
      final p = double.tryParse(s.replaceAll(',', '.'));
      return p != null && p > -90 && p <= 500 && p != 0 ? p : null;
    }

    final v = await askFields(
      context,
      'Zmień ceny: ${kind.label}',
      {'O ile procent (np. 5 albo -3)': ''},
      validate: (v) => parse(v[0]) == null
          ? 'Podaj liczbę od -89 do 500, różną od 0.'
          : null,
    );
    if (v == null || !mounted) return;
    if (!await confirm(
      context,
      'Zmienić wszystkie ceny (${kind.label}) o ${v[0]}%? Zapisane wyceny się nie zmienią.',
    )) {
      return;
    }
    widget.app.prices.changeByPercent(kind, parse(v[0])!);
    if (mounted) setState(() {});
  }

  Future<void> remove(PriceItem i) async {
    if (!await confirm(context, 'Usunąć „${i.name}” z cennika?')) return;
    widget.app.prices.delete(i.id);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final list = widget.app.prices
        .all()
        .where((i) => i.kind == kind && matches('${i.name} ${i.code}', query))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cennik'),
        actions: [
          if (widget.app.access.edits('item'))
            if (wide) ...[
              TextButton.icon(
                onPressed: import,
                icon: const Icon(Icons.content_paste),
                label: const Text('Wklej z arkusza'),
              ),
              TextButton.icon(
                onPressed: changePercent,
                icon: const Icon(Icons.percent),
                label: const Text('Zmień ceny'),
              ),
              const SizedBox(width: 8),
            ] else
              PopupMenuButton<VoidCallback>(
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: import,
                    child: const Text('Wklej z arkusza'),
                  ),
                  PopupMenuItem(
                    value: changePercent,
                    child: const Text('Zmień ceny o %'),
                  ),
                ],
              ),
        ],
      ),
      bottomNavigationBar: !widget.app.access.edits('item')
          ? null
          : ActionBar([
              BarAction(
                'Dodaj pozycję',
                () => edit(PriceItem(kind: kind)),
                accent: true,
              ),
            ]),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<ItemKind>(
              segments: [
                for (final k in ItemKind.values)
                  ButtonSegment(value: k, label: Text(k.label)),
              ],
              selected: {kind},
              onSelectionChanged: (s) => setState(() => kind = s.first),
            ),
          ),
          SearchField(
            hint: 'Nazwa lub kod…',
            onChanged: (v) => setState(() => query = v),
            onCode: openCode,
          ),
          Expanded(
            child: AppearList(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              header: [if (wide) PriceRow(widget.app, kind)],
              count: list.length,
              item: (context, n) {
                final i = list[n];
                if (wide) {
                  return PriceRow(
                    widget.app,
                    kind,
                    item: i,
                    onEdit: widget.app.access.edits('item')
                        ? () => edit(i)
                        : null,
                    onDelete: widget.app.access.deletes('item')
                        ? () => remove(i)
                        : null,
                  );
                }
                return Card(
                  child: ListTile(
                    title: Text(i.name),
                    subtitle: Text('${formatMoney(i.price)} netto / ${i.unit}'),
                    onTap: widget.app.access.edits('item')
                        ? () => edit(i)
                        : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
