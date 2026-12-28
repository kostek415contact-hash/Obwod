import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/purchases/data/purchase.dart';

/// Przyjęte zakupy z możliwością usunięcia pomyłki.
class PurchaseHistory extends StatelessWidget {
  const PurchaseHistory(this.app, this.onRemove, {super.key});
  final AppData app;
  final void Function(Purchase) onRemove;

  @override
  Widget build(BuildContext context) {
    final all = purchases(app).take(30).toList();
    if (all.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Przyjęte zakupy'),
        for (final p in all)
          Card(
            child: ExpansionTile(
              title: Text('${formatDay(p.first.day)} · pozycji: ${p.length}'),
              subtitle: Text(p.first.note),
              children: [
                for (final m in p)
                  ListTile(
                    dense: true,
                    title: Text(m.name),
                    trailing: Text('${formatQty(m.qty)} ${m.unit}'),
                  ),
                // serwer nie przyjmuje usuwania od każdego pracownika
                if (!app.sync.isWorker && app.sync.role != 'viewer')
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Usuń przyjęcie'),
                    onPressed: () => onRemove(p),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
