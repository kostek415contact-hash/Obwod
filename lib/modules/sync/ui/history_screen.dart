import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/ui/change_words.dart';

/// Kto, kiedy i co zmienił. Zmian nie da się poprawić ani usunąć.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen(this.app, {super.key});
  final AppData app;

  @override
  Widget build(BuildContext context) {
    // jedna karta na zapis rekordu: ta sama minuta, osoba i urządzenie
    final groups = <String, List<Change>>{};
    for (final c in app.sync.recentChanges()) {
      if (!worthShowing(c)) continue;
      final key = '${changeWhen(c)}|${c.device}|${c.kind}|${c.rid}';
      (groups[key] ??= []).add(c);
    }
    final all = groups.values.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Historia zmian')),
      body: Narrow(
        width: 720,
        child: all.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Historia zaczyna się od pierwszej synchronizacji.',
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: all.length,
                itemBuilder: (context, i) => _Entry(app, all[i]),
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
            for (final c in shown) Text(_line(c)),
            if (latest.length > shown.length)
              Text('i ${latest.length - shown.length} więcej'),
          ],
        ),
      ),
    );
  }

  String _line(Change c) {
    final field = fieldName(app, c.kind, c.rid, c.field);
    final value = valueWords(c.field, c.value);
    return field.isEmpty ? value : '$field: $value';
  }
}
