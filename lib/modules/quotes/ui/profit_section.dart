import 'package:flutter/material.dart';

import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/quotes/data/profit.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Zysk i koszty pod wyceną, tylko dla właściciela.
class ProfitSection extends StatefulWidget {
  const ProfitSection(this.app, this.quote, {required this.change, super.key});
  final AppData app;
  final Quote quote;

  /// Zapisuje zmianę w wycenie.
  final void Function(VoidCallback) change;
  @override
  State<ProfitSection> createState() => _ProfitSectionState();
}

class _ProfitSectionState extends State<ProfitSection> {
  Future<void> add() async {
    const cost = 'Koszt (bez rabatu)', labor = 'Robocizna (z rabatem)';
    final v = await askFields(
      context,
      'Dodaj do wyceny',
      {
        'Kwota netto (zł)': '',
        'Opis (np. dojazd, pomocnik)': '',
        'Rodzaj': cost,
      },
      choices: const {
        2: [cost, labor],
      },
      validate: (v) =>
          (parseMoney(v[0]) ?? 0) > 0 ? null : 'Podaj kwotę większą od zera.',
    );
    if (v == null || !mounted) return;
    final amount = parseMoney(v[0])!;
    widget.change(
      () => widget.quote.lines.add(
        v[2] == labor
            ? QuoteLine(
                kind: ItemKind.labor,
                name: v[1].isEmpty ? 'Robocizna' : v[1],
                unit: 'usł.',
                price: amount,
              )
            : QuoteLine.cost(v[1], amount),
      ),
    );
  }

  Widget _cost(String name, int amount, VoidCallback delete) => Row(
    children: [
      IconButton(
        icon: const Icon(Icons.delete_outline, size: 20),
        tooltip: 'Usuń koszt',
        onPressed: () async {
          if (!await confirm(context, 'Usunąć ten koszt?')) return;
          if (mounted) delete();
        },
      ),
      Expanded(child: Text(name)),
      Text(formatMoney(-amount), style: Theme.of(context).textTheme.bodySmall),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final costs = widget.app.payments.costs(widget.quote.id);
    final result = profitOf(
      widget.quote,
      widget.app.prices.all(),
      costs.fold(0, (s, c) => s + c.cost!),
    );
    Widget row(String a, int value) => Row(
      children: [
        Expanded(child: Text(a)),
        Text(formatMoney(value)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Zysk na zleceniu', style: theme.textTheme.titleMedium),
        row('Wycena netto', widget.quote.net),
        row('Materiały po cenach zakupu', -result.material),
        row('Inne koszty', -result.other),
        // każdy koszt w tej samej kolumnie co sumy; kosz po lewej
        for (final l in widget.quote.costs)
          _cost(
            l.name,
            l.value,
            () => widget.change(() => widget.quote.lines.remove(l)),
          ),
        // wpisy sprzed 0.25.1: własny wydatek, nie doliczany klientowi
        for (final c in costs)
          _cost(
            c.note.isEmpty ? 'Koszt własny' : '${c.note} (własny)',
            c.cost!,
            () {
              widget.app.payments.delete(c.id);
              setState(() {});
            },
          ),
        const Divider(),
        row('Zostaje (netto, przed podatkiem)', result.profit),
        if (result.unknown.isNotEmpty)
          Text(
            'Bez ceny zakupu, więc zysk jest zawyżony: '
            '${result.unknown.join(', ')}',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (result.estimated > 0)
          Text(
            'Pozycje liczone po dzisiejszej cenie zakupu: ${result.estimated}',
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: add,
            icon: const Icon(Icons.add),
            label: const Text('Dodaj koszt'),
          ),
        ),
      ],
    );
  }
}
