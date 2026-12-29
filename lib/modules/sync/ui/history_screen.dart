import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/sync/data/together.dart';
import 'package:obwod/modules/sync/ui/change_words.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';
import 'package:obwod/modules/sync/ui/review_cards.dart';

/// Kto, kiedy i co zmienił. Zmian nie da się poprawić ani usunąć.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen(this.app, {super.key});
  final AppData app;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: app.revision,
    builder: (context, _, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    // jedna karta na zapis rekordu: ta sama minuta, osoba i urządzenie
    final groups = <String, List<Change>>{};
    for (final c in app.sync.recentChanges()) {
      if (!worthShowing(c)) continue;
      final key = '${changeWhen(c)}|${c.device}|${c.kind}|${c.rid}';
      (groups[key] ??= []).add(c);
    }
    final all = groups.values.toList();
    final recent = app.sync.recentChanges();
    final merged = mergedRecords([
      for (final c in recent)
        if (worthShowing(c)) c,
    ]).take(3).toList();
    final taken = takenTogether(recent).take(3).toList();
    final checks = [
      for (final c in app.sync.conflicts())
        if (c.field.isNotEmpty) c,
    ];
    final top = <Widget>[
      if (checks.isNotEmpty)
        NetCard('Sprawdź: zmienione na dwóch (${checks.length})', [
          for (final c in checks.take(20))
            CheckCard(app, c, done: () => app.revision.value++),
        ]),
      if (merged.isNotEmpty)
        NetCard('Połączone bez pytania', [
          for (final m in merged)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                [
                  '${kindNames[m.kind] ?? m.kind}: '
                      '${recordName(app, m.kind, m.rid)}',
                  for (final c in m.changes)
                    '${changeWho(app, c)}, ${changeWhen(c)}: ${_line(app, c)}',
                  'Różne pola, więc zostały obie zmiany.',
                ].join('\n'),
              ),
            ),
        ]),
      for (final t in taken)
        NetCard('Magazyn: ${t.name}', [
          for (final e in t.byDevice.entries)
            NetRow(
              e.key == app.sync.device ? 'To urządzenie' : 'Inne urządzenie',
              '−${formatQty(e.value)} ${t.unit}',
            ),
          NetRow('Razem zeszło', '${formatQty(t.total)} ${t.unit}'),
        ]),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Historia zmian')),
      body: Narrow(
        width: 720,
        child: all.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Historia zaczyna się od pierwszej synchronizacji. Potem '
                    'widać tu zmiany ze wszystkich urządzeń.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: top.length + all.length + 1,
                itemBuilder: (context, i) => i < top.length
                    ? top[i]
                    : i < top.length + all.length
                    ? _Entry(app, all[i - top.length])
                    : const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Zmian nie da się nadpisać ani usunąć, serwer tylko '
                          'je dopisuje.',
                        ),
                      ),
              ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.app, this.changes);
  final AppData app;
  final List<Change> changes;

  @override
  Widget build(BuildContext context) {
    final first = changes.first;
    final name = recordName(app, first.kind, first.rid);
    // to samo pole poprawiane kilka razy w minucie: zostaje ostatnie
    final fields = <String>{};
    final latest = [
      for (final c in changes)
        if (fields.add(c.field)) c,
    ];
    final shown = latest.take(6);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${changeWhen(first)} · ${changeWho(app, first)}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            Text(
              '${kindNames[first.kind] ?? first.kind}'
              '${name.isEmpty ? '' : ': $name'}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final c in shown) Text(_line(app, c)),
            if (latest.length > shown.length)
              Text('i ${latest.length - shown.length} więcej'),
          ],
        ),
      ),
    );
  }
}

String _line(AppData app, Change c) {
  final field = fieldName(app, c.kind, c.rid, c.field);
  final value = valueWords(c.field, c.value);
  return field.isEmpty ? value : '$field: $value';
}
