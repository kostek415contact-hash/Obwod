import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/help.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/step_bar.dart';

/// Czy kursor stoi w polu tekstowym: wtedy zwykłe klawisze to tekst.
bool isTyping() =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>() !=
    null;

Future<void> showShortcuts(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Skróty klawiszowe'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (title, keys) in shortcutHelp) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              for (final (key, what) in keys)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 130,
                        child: Text(
                          key,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Expanded(child: Text(what)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Zamknij'),
      ),
    ],
  ),
);

/// Opis pól kroku o numerze [step].
Future<void> showStepHelp(BuildContext context, int step) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Jak wypełnić: ${stepNames[step]}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            for (final f in stepHelp[step])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(f.name),
                subtitle: Text(f.what),
              ),
          ],
        ),
      ),
    );

/// Szukanie punktu po nazwie, symbolu i miejscu; Enter bierze pierwszy.
Future<Circuit?> findPoint(BuildContext context, Protocol p) {
  var query = '';
  return showDialog<Circuit>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, redraw) {
        final found = [
          for (final c in p.ordered)
            if ('${c.name} ${c.symbol} ${placeName(c.level, c.room)}'
                .toLowerCase()
                .contains(query))
              c,
        ];
        return AlertDialog(
          title: const Text('Szukaj punktu'),
          content: SizedBox(
            width: 420,
            height: 360,
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Nazwa, symbol lub pomieszczenie',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => redraw(() => query = v.toLowerCase()),
                  onSubmitted: (_) {
                    if (found.isNotEmpty) Navigator.pop(context, found.first);
                  },
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: found.length,
                    itemBuilder: (_, i) => ListTile(
                      dense: true,
                      title: Text(
                        found[i].name.isEmpty
                            ? 'Punkt bez nazwy'
                            : found[i].name,
                      ),
                      subtitle: Text(placeName(found[i].level, found[i].room)),
                      trailing: Text(found[i].symbol),
                      onTap: () => Navigator.pop(context, found[i]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
