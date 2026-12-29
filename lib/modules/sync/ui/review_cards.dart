import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';
import 'package:obwod/modules/sync/ui/change_words.dart';

/// Pole zmienione na dwóch urządzeniach: obie wartości i decyzja.
class CheckCard extends StatelessWidget {
  const CheckCard(this.app, this.conflict, {required this.done, super.key});
  final AppData app;
  final Conflict conflict;
  final VoidCallback done;

  @override
  Widget build(BuildContext context) {
    final c = conflict;
    final theme = Theme.of(context);
    final sides = app.sync.sides(c.kind, c.rid, c.field);
    final name = recordName(app, c.kind, c.rid);
    final field = fieldName(app, c.kind, c.rid, c.field);
    final kept = valueWords(c.field, c.value);
    final other = valueWords(c.field, c.other);
    final deletion = c.field == '[0]';
    Widget side(String label, String value, {bool current = false}) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              current ? '$value · obowiązuje' : value,
              textAlign: TextAlign.right,
              style: current
                  ? const TextStyle(fontWeight: FontWeight.w700)
                  : null,
            ),
          ),
        ],
      ),
    );
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.tertiary, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [
                '${kindNames[c.kind]}${name.isEmpty ? '' : ': $name'}',
                if (field.isNotEmpty) field,
              ].join(', '),
              style: theme.textTheme.titleSmall,
            ),
            if (sides != null) ...[
              side(
                '${changeWho(app, sides.$1)}, ${changeWhen(sides.$1)}',
                kept,
                current: true,
              ),
              side(
                '${changeWho(app, sides.$2)}, ${changeWhen(sides.$2)}',
                deletion ? 'zmienione po usunięciu lub jest' : other,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () async {
                    // „sprawdź” przy usunięciu przywraca rekord
                    if (deletion &&
                        !await confirm(context, 'Przywrócić usunięty wpis?')) {
                      return;
                    }
                    app.sync.restore(c);
                    done();
                  },
                  child: Text(deletion ? 'Przywróć wpis' : 'Przywróć $other'),
                ),
                FilledButton(
                  onPressed: () {
                    app.sync.dismiss(c);
                    done();
                  },
                  child: const Text('Jest dobrze'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
