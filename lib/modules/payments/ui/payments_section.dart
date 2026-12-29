import 'package:flutter/material.dart';

import 'package:obwod/core/util/dates.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/payments/data/payments.dart';

/// Pieniądze widzi właściciel; bez serwera każdy, kto ma to urządzenie.
bool seesMoney(AppData app) => app.access.sees('payment');

/// „Wpłacono 500,00 zł, zostało 730,00 zł”.
String balance(int gross, int paid) {
  final left = gross - paid;
  final rest = left > 0
      ? 'zostało ${formatMoney(left)}'
      : left < 0
      ? 'nadpłata ${formatMoney(-left)}'
      : 'zapłacone w całości';
  return 'Wpłacono ${formatMoney(paid)}, $rest';
}

/// Zaliczki i płatności pod wyceną.
class PaymentsSection extends StatefulWidget {
  const PaymentsSection(this.app, this.quote, {this.onChanged, super.key});
  final AppData app;
  final Quote quote;
  final VoidCallback? onChanged;
  @override
  State<PaymentsSection> createState() => _PaymentsSectionState();
}

class _PaymentsSectionState extends State<PaymentsSection> {
  Future<void> add(String note, int suggested) async {
    final v = await askFields(
      context,
      note,
      {
        'Kwota (zł)': suggested > 0
            ? '${suggested ~/ 100},${(suggested % 100).toString().padLeft(2, '0')}'
            : '',
        'Opis (np. gotówka, przelew)': note,
      },
      validate: (v) =>
          (parseMoney(v[0]) ?? 0) > 0 ? null : 'Podaj kwotę większą od zera.',
    );
    if (v == null || !mounted) return;
    widget.app.payments.save(
      Payment(
        quoteId: widget.quote.id,
        day: DateTime.now().millisecondsSinceEpoch,
        amount: parseMoney(v[0])!,
        note: v[1],
      ),
    );
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.app.payments.ofQuote(widget.quote.id);
    final paid = list.fold(0, (sum, p) => sum + p.amount);
    final left = widget.quote.gross - paid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Płatności', style: Theme.of(context).textTheme.titleMedium),
        if (list.isNotEmpty) Text(balance(widget.quote.gross, paid)),
        for (final p in list)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(formatMoney(p.amount)),
            subtitle: Text(
              [formatDay(p.day), p.note].where((s) => s.isNotEmpty).join(' · '),
            ),
            trailing: !widget.app.access.deletes('payment')
                ? null
                : IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Usuń wpłatę',
                    onPressed: () async {
                      if (!await confirm(context, 'Usunąć tę wpłatę?')) return;
                      widget.app.payments.delete(p.id);
                      if (mounted) setState(() {});
                      widget.onChanged?.call();
                    },
                  ),
          ),
        if (widget.app.access.edits('payment'))
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => add('Zaliczka', 0),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Zaliczka'),
              ),
              OutlinedButton.icon(
                onPressed: () => add('Płatność', left > 0 ? left : 0),
                icon: const Icon(Icons.done_all),
                label: const Text('Płatność'),
              ),
            ],
          ),
      ],
    );
  }
}
