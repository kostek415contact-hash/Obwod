import 'package:flutter/material.dart';

import 'package:obwod/core/ui/ask_fields.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';

/// Seria punktów na szerokim ekranie: pola po lewej, obok to, co powstanie.
/// Pola i ich kolejność są te same co w małym oknie.
class SeriesScreen extends StatefulWidget {
  const SeriesScreen({
    required this.labels,
    required this.initial,
    required this.choices,
    required this.picks,
    required this.validate,
    required this.build,
    this.dependent = const {},
    this.others = const [],
    super.key,
  });
  final List<String> labels, initial;

  /// Pola wybierane (bez wpisywania) i podpowiedzi pod polami.
  final Map<int, List<String>> choices, picks;
  final Map<int, DependentPicks> dependent;
  final String? Function(List<String>) validate;
  final List<Circuit> Function(List<String>) build;

  /// Inne sposoby dodania punktów: zamykają serię i otwierają wybrany.
  final List<(String, VoidCallback)> others;

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  late final values = [...widget.initial];
  late final controllers = [
    for (final v in widget.initial) TextEditingController(text: v),
  ];

  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void put(int i, String v) => setState(() {
    final changed = values[i] != v;
    set(i, v);
    if (!changed) return;
    // model innego producenta nie pasuje
    for (final MapEntry(key: to, value: (from, _))
        in widget.dependent.entries) {
      if (from == i) set(to, '');
    }
  });

  void set(int i, String v) {
    values[i] = v;
    if (controllers[i].text != v) controllers[i].text = v;
  }

  List<String>? hints(int i) => switch (widget.dependent[i]) {
    (final from, final options) => options(values[from]),
    null => widget.picks[i],
  };

  Widget chips(int i, List<String> options) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final o in options)
        ChoiceChip(
          label: Text(o),
          selected: values[i] == o,
          onSelected: (_) => put(i, o),
        ),
    ],
  );

  Widget field(int i) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.choices[i] case final options?) ...[
          Text(widget.labels[i]),
          const SizedBox(height: 4),
          chips(i, options),
        ] else ...[
          TextField(
            controller: controllers[i],
            autofocus: i == 0,
            decoration: InputDecoration(
              labelText: widget.labels[i],
              border: const OutlineInputBorder(),
            ),
            onChanged: (v) => put(i, v),
          ),
          if (hints(i) case final options? when options.isNotEmpty) ...[
            const SizedBox(height: 4),
            chips(i, options),
          ],
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final trimmed = [for (final v in values) v.trim()];
    final error = widget.validate(trimmed);
    final made = error == null ? widget.build(trimmed) : const <Circuit>[];
    void add() => Navigator.pop(context, made);
    Widget column(String title, List<int> fields) => Expanded(
      child: FocusTraversalGroup(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(6),
          child: Section(title, [for (final i in fields) field(i)]),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Seria punktów')),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.others.isNotEmpty &&
                MediaQuery.sizeOf(context).width >= 1400)
              SizedBox(
                width: 220,
                child: ListView(
                  padding: const EdgeInsets.all(6),
                  children: [
                    const Card(
                      child: ListTile(title: Text('Seria'), selected: true),
                    ),
                    for (final (label, open) in widget.others)
                      Card(
                        child: ListTile(
                          title: Text(label),
                          onTap: () {
                            Navigator.pop(context);
                            open();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            // ilość, nazwa, miejsce
            column('Punkty i miejsce', const [0, 1, 16, 2, 3, 10, 11]),
            column('Zabezpieczenie', const [4, 5, 12, 13]),
            column('RCD i izolacja', const [6, 7, 8, 14, 15, 9]),
            SizedBox(
              width: 340,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Section('Powstanie', [
                  SizedBox(
                    height: (MediaQuery.sizeOf(context).height - 260).clamp(
                      120,
                      900,
                    ),
                    child: error != null
                        ? Text(error)
                        : ListView(
                            children: [
                              for (final c in made)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    c.name.isEmpty ? 'bez nazwy' : c.name,
                                  ),
                                  subtitle: Text(
                                    [
                                      c.symbol,
                                      c.floor,
                                      c.room,
                                      if (c.amps != null)
                                        '${c.type}${formatNumber(c.amps)}',
                                      if (c.hasRcd && !c.rcdShared)
                                        'pomiar RCD',
                                      if (!c.isoShared) 'pomiar izolacji',
                                    ].where((s) => s.isNotEmpty).join(' · '),
                                  ),
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: made.isEmpty ? null : add,
                    child: Text('Dodaj punkty: ${made.length}'),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
