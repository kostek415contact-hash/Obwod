import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import 'pricelist.dart';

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
    final v = await askFields(
      context,
      item.kind == ItemKind.labor ? 'Usługa' : 'Materiał',
      {
        'Nazwa': item.name,
        'Jednostka': item.unit,
        'Cena sprzedaży netto (zł)': item.price == 0
            ? ''
            : (item.price / 100).toStringAsFixed(2),
        if (material)
          'Cena zakupu netto (zł)': item.buyPrice == null
              ? ''
              : (item.buyPrice! / 100).toStringAsFixed(2),
        if (material) 'Kod kreskowy': item.code,
      },
      validate: (v) {
        if (v[0].isEmpty) return 'Podaj nazwę.';
        if (parseMoney(v[2]) == null) return 'Błędna cena sprzedaży.';
        if (material && v[3].isNotEmpty && parseMoney(v[3]) == null) {
          return 'Błędna cena zakupu.';
        }
        return null;
      },
    );
    if (v == null) return;
    item
      ..name = v[0]
      ..unit = v[1].isEmpty ? 'szt.' : v[1]
      ..price = parseMoney(v[2])!;
    if (material) {
      item
        ..buyPrice = parseMoney(v[3])
        ..code = v[4];
    }
    widget.app.prices.save(item);
    if (mounted) setState(() {});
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => edit(PriceItem(kind: kind)),
        icon: const Icon(Icons.add),
        label: const Text('Dodaj pozycję'),
      ),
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
            hint: 'Szukaj w cenniku…',
            onChanged: (v) => setState(() => query = v),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                for (final i in list)
                  ListTile(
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
