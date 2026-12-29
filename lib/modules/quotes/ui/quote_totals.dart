import 'package:flutter/material.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Netto, rabat i suma brutto nad przyciskami.
class QuoteTotals extends StatelessWidget {
  const QuoteTotals(this.q, {this.paid = 0, super.key});
  final Quote q;

  /// Suma zaliczek i płatności.
  final int paid;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Netto ${formatMoney(q.net)} · VAT ${q.vatLabel}'
              '${q.discount > 0 ? ' · rabat ${formatMoney(q.discount)}' : ''}'
              '${paid > 0 ? '\nBrutto ${formatMoney(q.gross)} · wpłacono ${formatMoney(paid)}\n${q.gross < paid ? 'Nadpłata' : 'Do zapłaty'}:' : ''}',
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
                  formatMoney(paid > 0 ? (q.gross - paid).abs() : q.gross),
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
