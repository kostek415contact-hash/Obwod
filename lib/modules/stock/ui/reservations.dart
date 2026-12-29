import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/stock/data/stock.dart';

/// Czynne rezerwacje jednego materiału albo jednego klienta, z cofaniem.
class Reservations extends StatelessWidget {
  const Reservations(
    this.app, {
    super.key,
    this.itemId,
    this.clientId,
    required this.onChanged,
  });
  final AppData app;
  final String? itemId, clientId;
  final VoidCallback onChanged;

  Future<void> cancel(BuildContext context, StockMove m, int reserved) async {
    final v = await askFields(
      context,
      'Cofnij rezerwację',
      {'Ilość (${m.unit})': formatQty(reserved)},
      validate: (v) =>
          (parseQty(v[0]) ?? 0) > 0 ? null : 'Podaj ilość większą od zera.',
    );
    if (v == null) return;
    app.stock.cancel(m.itemId, m.clientId, parseQty(v[0])!);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final groups = <(String, String?), List<StockMove>>{};
    for (final m in app.stock.all()) {
      if (itemId != null && m.itemId != itemId) continue;
      if (clientId != null && m.clientId != clientId) continue;
      groups.putIfAbsent((m.itemId, m.clientId), () => []).add(m);
    }
    final rows = [
      for (final g in groups.values)
        if (levelOf(g).reserved > 0) (g.first, levelOf(g).reserved),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text(
            'Zarezerwowane',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final (m, reserved) in rows)
          Card(
            child: ListTile(
              title: Text(
                itemId == null
                    ? m.name
                    : app.clients.byId(m.clientId)?.name ?? 'Bez klienta',
              ),
              subtitle: Text('${formatQty(reserved)} ${m.unit}'),
              trailing: !app.access.edits('stock')
                  ? null
                  : TextButton(
                      onPressed: () => cancel(context, m, reserved),
                      child: const Text('Cofnij'),
                    ),
            ),
          ),
      ],
    );
  }
}
