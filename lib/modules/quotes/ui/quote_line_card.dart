import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Pozycja wyceny z ceną, ilością i przyciskami mniej / więcej.
class QuoteLineCard extends StatelessWidget {
  const QuoteLineCard(
    this.l, {
    required this.onRemove,
    required this.onStep,
    required this.onQty,
    this.note,
    super.key,
  });
  final QuoteLine l;

  /// Wyróżniona informacja pod pozycją, np. o rezerwacji.
  final String? note;
  final VoidCallback onRemove, onQty;
  final void Function(int) onStep;

  @override
  Widget build(BuildContext context) {
    final muted = Palette.of(context).muted;
    const bold = TextStyle(fontWeight: FontWeight.bold, fontSize: 16);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(l.name, style: bold)),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(formatMoney(l.value), style: bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Usuń pozycję',
                  onPressed: onRemove,
                  icon: Icon(Icons.close, size: 18, color: muted),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatMoney(l.price)} / ${l.unit}',
                    style: TextStyle(color: muted),
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Mniej',
                  onPressed: l.qty > 1000 ? () => onStep(-1000) : null,
                  icon: const Icon(Icons.remove),
                ),
                TextButton(
                  onPressed: onQty,
                  child: Text(
                    formatQty(l.qty),
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: Palette.of(context).accent,
                    foregroundColor: Palette.of(context).onAccent,
                  ),
                  tooltip: 'Więcej',
                  onPressed: () => onStep(1000),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (note case final text?)
              Row(
                children: [
                  Icon(
                    Icons.bookmark_added,
                    size: 18,
                    color: Palette.of(context).accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
