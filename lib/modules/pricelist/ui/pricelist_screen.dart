import 'package:flutter/material.dart';

import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/util/units.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/pricelist/data/markup.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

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
    final material = item.kind == ItemKind.material;
    final isNew = item.name.isEmpty;
    final title = material ? 'Materiał' : 'Usługa';
    final price = item.price == 0 ? '' : moneyText(item.price);
    final v = await askFields(
      context,
      title,
      material
          ? {
              'Nazwa': item.name,
              'Jednostka': item.unit,
              'Cena zakupu netto (zł)': moneyText(item.buyPrice),
              'Narzut (%)': isNew
                  ? widget.app.settings.get('markup')
                  : markupText(item.buyPrice, item.price),
              'Cena sprzedaży netto (zł)': price,
              'Kody (oddziel ; , karton: kod*100)': item.code,
            }
          : {
              'Nazwa': item.name,
              'Jednostka': item.unit,
              'Cena sprzedaży netto (zł)': price,
            },
      choices: const {1: units},
      scanFields: material ? const {5} : const {},
      // zakup i narzut liczą cenę, a wpisana cena pokazuje narzut
      onChanged: !material
          ? null
          : (changed, f) {
              if (changed < 2 || changed > 4) return;
              final (markup, sale) = recalculate(
                changed - 2,
                f[2].text,
                f[3].text,
                f[4].text,
              );
              if (f[3].text != markup) f[3].text = markup;
              if (f[4].text != sale) f[4].text = sale;
            },
      validate: (v) {
        if (v[0].isEmpty) return 'Podaj nazwę.';
        if (material && v[2].isNotEmpty && parseMoney(v[2]) == null) {
          return 'Błędna cena zakupu.';
        }
        if (parseMoney(v[material ? 4 : 2]) == null) {
          return 'Błędna cena sprzedaży.';
        }
        return null;
      },
    );
    if (v == null) return;
    item
      ..name = v[0]
      ..unit = v[1].isEmpty ? 'szt.' : v[1]
      ..price = parseMoney(v[material ? 4 : 2])!;
    if (material) {
      item
        ..buyPrice = parseMoney(v[2])
        ..code = v[5];
      // następny nowy materiał dostanie ten sam narzut
      if (parseMarkup(v[3]) != null) widget.app.settings.set('markup', v[3]);
    }
    widget.app.prices.save(item);
    if (mounted) setState(() {});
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

  @override
  Widget build(BuildContext context) {
    final list = widget.app.prices
        .all()
        .where((i) => i.kind == kind && matches('${i.name} ${i.code}', query))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cennik'),
        actions: [
          IconButton(
            onPressed: import,
            tooltip: 'Importuj (wklej)',
            icon: const Icon(Icons.content_paste),
          ),
          IconButton(
            onPressed: changePercent,
            tooltip: 'Zmień ceny o %',
            icon: const Icon(Icons.percent),
          ),
        ],
      ),
      bottomNavigationBar: ActionBar([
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
              count: list.length,
              item: (context, n) {
                final i = list[n];
                return Card(
                  child: ListTile(
                    title: Text(i.name),
                    subtitle: Text('${formatMoney(i.price)} netto / ${i.unit}'),
                    onTap: () => edit(i),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Usuń',
                      onPressed: () async {
                        if (!await confirm(
                          context,
                          'Usunąć „${i.name}” z cennika?',
                        )) {
                          return;
                        }
                        widget.app.prices.delete(i.id);
                        if (mounted) setState(() {});
                      },
                    ),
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
