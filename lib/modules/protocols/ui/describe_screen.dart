import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/describe.dart';

/// Opis słowami; lista powstaje w trakcie pisania. Zwraca wybrane obwody.
class DescribeScreen extends StatefulWidget {
  const DescribeScreen({super.key});

  @override
  State<DescribeScreen> createState() => _DescribeScreenState();
}

/// Podpowiedzi dopisywane dotknięciem, żeby mniej pisać na telefonie.
const _hints = [
  'Parter', '1 piętro', 'kuchnia', 'salon', 'łazienka', 'pokój', 'korytarz', //
  'garaż', 'gniazda', 'oświetlenie', 'płyta 3 fazy', 'B10', 'B16', 'C16',
  'rcd 30 mA typ A', 'bez rcd',
];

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

  String key(int i) => '$i ${found.groups[i].summary}';

  void append(String word) {
    final t = text.text;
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
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final h in _hints)
                    ActionChip(label: Text(h), onPressed: () => append(h)),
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
