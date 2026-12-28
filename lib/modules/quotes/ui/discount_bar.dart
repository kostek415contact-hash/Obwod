import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Gotowe rabaty na robociznę i własny: procent albo kwota.
class DiscountBar extends StatelessWidget {
  const DiscountBar(this.q, {required this.change, super.key});
  final Quote q;

  /// Zapisuje zmianę w wycenie.
  final void Function(VoidCallback) change;

  Future<void> customDiscount(BuildContext context) async {
    final v = await askFields(
      context,
      'Rabat na robociznę',
      {
        'Procent': q.discountPercent > 0 ? '${q.discountPercent}' : '',
        'albo kwota (zł)': '',
      },
      validate: (v) {
        final p = int.tryParse(v[0]);
        if (v[0].isNotEmpty && v[1].isNotEmpty) {
          return 'Wypełnij tylko jedno pole.';
        }
        if (v[0].isNotEmpty && (p == null || p < 0 || p > 100)) {
          return 'Procent od 0 do 100.';
        }
        if (v[1].isNotEmpty && parseMoney(v[1]) == null) return 'Błędna kwota.';
        return null;
      },
    );
    if (v == null || !context.mounted) return;
    change(() {
      q.discountPercent = int.tryParse(v[0]) ?? 0;
      q.discountAmount = parseMoney(v[1]) ?? 0;
    });
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const Text('Rabat na robociznę'),
      for (final p in [0, 5, 10])
        ChoiceChip(
          label: Text('$p%'),
          selected: q.discountAmount == 0 && q.discountPercent == p,
          onSelected: (_) => change(() {
            q.discountPercent = p;
            q.discountAmount = 0;
          }),
        ),
      ChoiceChip(
        label: Text(
          q.discountAmount > 0
              ? formatMoney(q.discountAmount)
              : [0, 5, 10].contains(q.discountPercent)
              ? 'Inny'
              : '${q.discountPercent}%',
        ),
        selected:
            q.discountAmount > 0 || ![0, 5, 10].contains(q.discountPercent),
        onSelected: (_) => customDiscount(context),
      ),
      if ((q.discountPercent > 0 || q.discountAmount > 0) &&
          q.discountBase == 0)
        Text(
          'Rabat nic nie odejmuje: w wycenie nie ma robocizny, '
          'a koszty dodatkowe są bez rabatu.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}
