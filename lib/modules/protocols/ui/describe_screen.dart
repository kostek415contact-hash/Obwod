import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/describe.dart';
import 'package:obwod/modules/protocols/data/presets.dart';

/// Opis słowami; lista powstaje w trakcie pisania. Zwraca wybrane obwody.
class DescribeScreen extends StatefulWidget {
  const DescribeScreen(this.app, {super.key});
  final AppData app;

  @override
  State<DescribeScreen> createState() => _DescribeScreenState();
}

/// Gotowe słowa dopisywane dotknięciem, żeby prawie nie pisać.
const _picks = <String, List<String>>{
  'Miejsce': [
    'kuchnia', 'salon', 'łazienka', 'pokój', 'sypialnia', 'korytarz', //
    'garaż', 'kotłownia', 'parter', '1 piętro', 'piwnica', 'poddasze',
  ],
  'Ile': ['1', '2', '3', '4', '5', '6', '8', '10'],
  'Co': [
    'gniazda', 'oświetlenie', 'płyta 3 fazy', 'piekarnik', 'pralka', //
    'zmywarka', 'lodówka', 'bojler', 'gniazdo siłowe',
  ],
  'Zab.': ['B10', 'B16', 'B20', 'C16', 'C20', 'B25'],
  'RCD': ['rcd 30 mA typ A', 'rcd 30 mA typ AC', 'bez rcd'],
};

class _DescribeScreenState extends State<DescribeScreen> {
  final text = TextEditingController();
  Described found = (groups: [], unknown: []);

  /// Odznaczone pozycje po opisie, żeby dopisywanie ich nie przywracało.
  final skipped = <String>{};

  @override
  void initState() {
    super.initState();
    text.addListener(() => setState(() => found = describe(text.text)));
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  /// Teksty sprzed kolejnych dotknięć, do cofania.
  final undo = <String>[];

  late final presets = readPresets(widget.app.settings.get('presets'));

  void store() => widget.app.settings.set('presets', writePresets(presets));

  Future<void> savePreset() async {
    final v = await askFields(context, 'Zapisz jako zestaw', {
      'Nazwa zestawu': '',
    }, validate: (v) => v[0].isEmpty ? 'Podaj nazwę.' : null);
    if (v == null || !mounted) return;
    setState(() => presets[v[0]] = text.text.trim());
    store();
  }

  Future<void> dropPreset(String name) async {
    if (!await confirm(context, 'Usunąć zestaw $name?') || !mounted) return;
    setState(() => presets.remove(name));
    store();
  }

  String key(int i) => '$i ${found.groups[i].summary}';

  void append(String word) {
    final t = text.text;
    undo.add(t);
    final value = t.isEmpty || t.endsWith(' ') || t.endsWith('\n')
        ? '$t$word '
        : '$t $word ';
    text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chosen = [
      for (final (i, g) in found.groups.indexed)
        if (!skipped.contains(key(i))) g,
    ];
    final count = chosen.fold(0, (s, g) => s + g.count);
    final error = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: const Text('Punkty z opisu')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              TextField(
                controller: text,
                autofocus: true,
                minLines: 3,
                maxLines: 10,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Opisz instalację',
                  hintText:
                      'Kuchnia: 4 gniazda B16, płyta 3 fazy. '
                      'Salon 2 lampy. RCD 30 mA typ A.',
                  hintMaxLines: 3,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 4),
              for (final row in _picks.entries)
                QuickPicks(row.value, append, label: row.key),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: undo.isEmpty
                        ? null
                        : () => text.text = undo.removeLast(),
                    icon: const Icon(Icons.undo),
                    label: const Text('Cofnij'),
                  ),
                  TextButton.icon(
                    onPressed: text.text.trim().isEmpty ? null : savePreset,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('Zapisz jako zestaw'),
                  ),
                  for (final e in presets.entries)
                    InputChip(
                      label: Text(e.key),
                      onPressed: () => append(e.value),
                      onDeleted: () => dropPreset(e.key),
                    ),
                ],
              ),
              if (found.unknown.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'Nie rozumiem: ${found.unknown.join(', ')}',
                    style: TextStyle(color: error),
                  ),
                ),
              for (final (i, g) in found.groups.indexed)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: !skipped.contains(key(i)),
                  title: Text(g.summary),
                  subtitle: g.assumed
                      ? Text(
                          'Zabezpieczenie przyjęte typowe, sprawdź.',
                          style: TextStyle(color: error),
                        )
                      : null,
                  onChanged: (v) => setState(
                    () => v == true
                        ? skipped.remove(key(i))
                        : skipped.add(key(i)),
                  ),
                ),
              if (found.groups.isNotEmpty) ...[
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: count == 0
                      ? null
                      : () => Navigator.pop(context, chosen),
                  child: Text('Dodaj punkty: $count'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
