import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

/// Wiersz cennika na szerokim ekranie; bez [item] to nagłówek tabeli.
class PriceRow extends StatelessWidget {
  const PriceRow(
    this.app,
    this.kind, {
    this.item,
    this.onEdit,
    this.onDelete,
    super.key,
  });
  final AppData app;
  final ItemKind kind;
  final PriceItem? item;
  final VoidCallback? onEdit, onDelete;

  Widget cell(String text, {bool head = false, double width = 130}) => SizedBox(
    width: width,
    child: Text(
      text,
      textAlign: TextAlign.right,
      style: head ? const TextStyle(fontWeight: FontWeight.bold) : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final i = item;
    final head = i == null;
    final stock = kind == ItemKind.material;
    final buy = i?.buyPrice;
    final min = i?.minQty;
    final have = i != null && stock ? app.stock.level(i.id).available : 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  i?.name ?? 'Nazwa',
                  style: head
                      ? const TextStyle(fontWeight: FontWeight.bold)
                      : null,
                ),
              ),
              cell(i?.unit ?? 'Jedn.', head: head, width: 70),
              if (stock)
                cell(
                  head ? 'Zakup' : (buy == null ? '—' : formatMoney(buy)),
                  head: head,
                ),
              cell(head ? 'Sprzedaż netto' : formatMoney(i.price), head: head),
              if (stock) ...[
                cell(head ? 'Wolne' : formatQty(have), head: head, width: 90),
                cell(
                  head ? 'Minimum' : (min == null ? '—' : formatQty(min)),
                  head: head,
                  width: 90,
                ),
              ],
              const SizedBox(width: 8),
              if (head)
                const SizedBox(width: 48, height: 40)
              else
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Usuń',
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
