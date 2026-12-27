import 'package:flutter/material.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Netto, rabat i suma brutto nad przyciskami.
class QuoteTotals extends StatelessWidget {
  const QuoteTotals(this.q, {super.key});
  final Quote q;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Netto ${formatMoney(q.net)} · VAT ${q.vat}%'
              '${q.discount > 0 ? ' · rabat ${formatMoney(q.discount)}' : ''}',
              style: const TextStyle(color: Color(0xFFC4C9CF), fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            // kwota kończy się równo z przyciskami pod spodem
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ChangingText(
                  formatMoney(q.gross),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
