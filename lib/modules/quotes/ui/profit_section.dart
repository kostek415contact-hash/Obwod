import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/payments/data/payments.dart';
import 'package:obwod/modules/quotes/data/profit.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Zysk i koszty pod wyceną, tylko dla właściciela.
class ProfitSection extends StatefulWidget {
  const ProfitSection(this.app, this.quote, {super.key});
  final AppData app;
  final Quote quote;
  @override
  State<ProfitSection> createState() => _ProfitSectionState();
}

class _ProfitSectionState extends State<ProfitSection> {
  Future<void> add() async {
    final v = await askFields(
      context,
      'Koszt zlecenia',
      {'Kwota netto (zł)': '', 'Opis (np. dojazd, pomocnik)': ''},
      validate: (v) =>
          (parseMoney(v[0]) ?? 0) > 0 ? null : 'Podaj kwotę większą od zera.',
    );
    if (v == null || !mounted) return;
    widget.app.payments.save(
      Payment(
        quoteId: widget.quote.id,
        day: DateTime.now().millisecondsSinceEpoch,
        amount: 0,
        cost: parseMoney(v[0])!,
        note: v[1],
      ),
    );
    setState(() {});
  }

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
        for (final c in costs)
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: 'Usuń koszt',
                onPressed: () async {
                  if (!await confirm(context, 'Usunąć ten koszt?')) return;
                  widget.app.payments.delete(c.id);
                  if (mounted) setState(() {});
                },
              ),
              Expanded(child: Text(c.note.isEmpty ? 'Koszt' : c.note)),
              Text(formatMoney(-c.cost!), style: theme.textTheme.bodySmall),
            ],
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
