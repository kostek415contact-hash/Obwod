import 'package:flutter/material.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/scanner/ui/scanner.dart';
import 'package:obwod/modules/stock/data/stock.dart';
import 'package:obwod/modules/purchases/data/purchase.dart';
import 'package:obwod/modules/purchases/data/receipt_parser.dart';

/// Jedna pozycja z paragonu i to, z czym w cenniku ją dopasowano.
class PurchaseRowCard extends StatelessWidget {
  const PurchaseRowCard(
    this.row,
    this.levels, {
    required this.onChoose,
    required this.onEdit,
    required this.onScan,
    required this.onRemove,
    required this.onSplit,
    super.key,
  });
  final PurchaseRow row;
  final Map<String, Level> levels;
  final VoidCallback onChoose, onEdit, onScan, onRemove;

  /// Czy liczyć opakowanie z nazwy jako sztuki.
  final ValueChanged<bool> onSplit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = row.line;
    final item = row.item;
    final saved = [for (final c in codesOf(item?.code ?? '')) c.code];
    final level = item == null ? null : levels[item.id] ?? Level();
    final status = item != null
        ? '${level!.stock > 0 ? 'Jest w magazynie' : 'W cenniku, brak na stanie'}: '
              '${item.name} (${formatQty(level.stock)} ${item.unit})'
        : row.create
        ? 'Nowy materiał'
        : 'Są podobne pozycje, wybierz';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(line.name, style: theme.textTheme.titleSmall),
            if (row.read != null && row.read != line.name)
              Text('Odczytano: ${row.read}', style: theme.textTheme.bodySmall),
            if (line.pack > 1)
              Text(
                '${formatQty(line.stockQty)} szt. × '
                '${formatMoney(line.stockPrice)}',
                style: theme.textTheme.titleMedium,
              ),
            Text(
              '${line.pack > 1 ? 'Na paragonie: ' : ''}'
              '${formatQty(line.qty)} ${line.unit} × '
              '${formatMoney(line.price)}'
              '${line.discount > 0 ? ' − rabat ${formatMoney(line.discount)}' : ''}'
              ' = '
              '${formatMoney(line.total ?? line.computed)}',
            ),
            if (!line.consistent)
              Text(
                'Sprawdź: ilość × cena to ${formatMoney(line.computed)}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (line.unit == 'szt.' &&
                (line.manualPack ?? packIn(line.name)) > 1)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Opakowanie po '
                  '${line.manualPack ?? packIn(line.name)} szt.',
                ),
                value: line.split,
                onChanged: (v) => onSplit(v!),
              ),
            Text(
              status,
              style: TextStyle(
                color: row.decided
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
              ),
            ),
            if (item != null && item.unit != line.unit)
              Text(
                'W cenniku jednostka to ${item.unit}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (item != null && row.codes.isEmpty)
              Text(
                saved.isEmpty
                    ? 'Brak zapisanego kodu'
                    : 'Kod zapisany: ${saved.join(', ')}',
              ),
            for (final c in row.codes)
              Text(
                saved.any((s) => s.toUpperCase() == c.code.toUpperCase())
                    ? '✓ Kod ${c.code} już jest zapisany'
                    : 'Nowy kod ${c.code}'
                          '${c.pack > 1 ? ' (po ${c.pack})' : ''}: '
                          'zapisze się po przyjęciu',
              ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(onPressed: onChoose, child: const Text('Wybierz')),
                TextButton(onPressed: onEdit, child: const Text('Popraw')),
                if (canScan)
                  TextButton.icon(
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Kod'),
                    onPressed: onScan,
                  ),
                TextButton(onPressed: onRemove, child: const Text('Usuń')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
