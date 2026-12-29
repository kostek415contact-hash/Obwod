import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rows.dart';
import 'package:obwod/core/data/database.dart';

part 'tables_rows.dart';

/// Wiersze pomiarów uziomów, kabli i urządzeń.
class MeasureRows extends StatefulWidget {
  const MeasureRows(this.p, this.survey, {required this.change, super.key});
  final Protocol p;
  final String survey;
  final void Function(VoidCallback) change;
  @override
  State<MeasureRows> createState() => _MeasureRowsState();
}

class _MeasureRowsState extends State<MeasureRows> {
  Protocol get p => widget.p;

  /// Odświeża pola po wstawieniu gotowej wartości.
  int picked = 0;

  final sideways = ScrollController();

  @override
  void dispose() {
    sideways.dispose();
    super.dispose();
  }

  void change(VoidCallback update) {
    widget.change(update);
    setState(() {});
  }

  Widget field(
    MeasureRow r,
    String name,
    String label, {
    bool number = true,
    String allowed = r'[0-9.,]',
    String? hint,
  }) => TextFormField(
    key: ValueKey('${r.id}.$name#$picked'),
    initialValue: r.get(name),
    keyboardType: number ? TextInputType.visiblePassword : null,
    autocorrect: false,
    inputFormatters: number
        ? [FilteringTextInputFormatter.allow(RegExp(allowed))]
        : null,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      // wartość z tablicy widać bez wchodzenia w pole
      floatingLabelBehavior: hint == null ? null : FloatingLabelBehavior.always,
      isDense: true,
    ),
    // ocena pod polami liczy się od razu
    onChanged: (v) => change(() => r.set(name, v.trim())),
  );

  Widget chips(
    Map<String, String> options,
    String selected,
    void Function(String) set,
  ) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final o in options.entries)
        ChoiceChip(
          label: Text(o.value),
          selected: selected == o.key,
          onSelected: (on) => change(() {
            set(on ? o.key : '');
            picked++;
          }),
        ),
    ],
  );

  Widget picks(
    MeasureRow r,
    String name,
    List<String> values, [
    String label = '',
  ]) => QuickPicks(
    values,
    (v) => change(() {
      r.set(name, v);
      picked++;
    }),
    label: label,
  );

  Color color(Verdict v) => switch (v) {
    Verdict.ok => Colors.green,
    Verdict.fail => Theme.of(context).colorScheme.error,
    Verdict.incomplete => Theme.of(context).colorScheme.outline,
  };

  Widget frame(
    MeasureRow r,
    String title,
    String remove,
    List<Widget> children,
  ) => Card(
    key: ValueKey(r.id),
    margin: const EdgeInsets.only(bottom: 10),
    clipBehavior: Clip.antiAlias,
    child: Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color(r.verdict), width: 5)),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: field(r, 'name', title, number: false)),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: remove,
                onPressed: () async {
                  if (await confirm(context, '$remove?') && mounted) {
                    change(r.remove);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );

  Widget result(MeasureRow r, String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      r.verdict == Verdict.incomplete
          ? text
          : '$text · ocena ${r.verdict.label}',
      style: TextStyle(
        color: r.verdict == Verdict.incomplete ? null : color(r.verdict),
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  /// Pola na wyniki: trzy w rzędzie na telefonie, pięć na szerszym ekranie.
  Widget readings(InsulationRow r) => LayoutBuilder(
    builder: (context, size) {
      final perRow = size.maxWidth < 420 ? 3 : 5;
      final width = (size.maxWidth - 6 * (perRow - 1)) / perRow;
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final pair in r.pairs)
            SizedBox(
              width: width,
              child: field(r, pair, pair, allowed: r'[0-9.,> ]'),
            ),
        ],
      );
    },
  );

  Widget addButton(String label, void Function(String id) add) => Align(
    alignment: Alignment.centerLeft,
    child: FilledButton.icon(
      onPressed: () => change(() => add(newId())),
      icon: const Icon(Icons.add),
      label: Text(label),
    ),
  );

  bool get wide => MediaQuery.sizeOf(context).width >= 900;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: switch (widget.survey) {
      'earth' => [
        for (final (i, r) in earthRows(p).indexed) earth(i + 1, r),
        addButton('Dodaj uziom', (id) => addEarthRow(p, id)),
        const SizedBox(height: 16),
        const Text('Stan gruntu w czasie pomiaru'),
        const SizedBox(height: 4),
        chips(
          soils,
          p.forms['earth.soil'] ?? '',
          (v) => v.isEmpty
              ? p.forms.remove('earth.soil')
              : p.forms['earth.soil'] = v,
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Suchy to zwykle czerwiec–wrzesień, poza 3 dniami po długich, '
            'obfitych opadach.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ],
      'other' => [
        for (final r in otherRows(p))
          frame(r, 'Badany punkt', 'Usuń wiersz', [
            field(r, 'rodzaj', 'Rodzaj pomiaru', number: false),
            const SizedBox(height: 6),
            for (final (i, (label, value)) in r.values.indexed) ...[
              TextFormField(
                key: ValueKey('${r.id}.w$i#$picked'),
                initialValue: value,
                decoration: InputDecoration(
                  labelText: label.isEmpty ? 'Wartość' : label,
                  isDense: true,
                ),
                onChanged: (v) => change(() {
                  final list = r.values;
                  // wyczyszczone pole zostaje, żeby można było wpisać od nowa
                  list[i] = (label, v.trim().isEmpty ? '-' : v.trim());
                  r.setValues(list);
                }),
              ),
              const SizedBox(height: 6),
            ],
            TextButton.icon(
              onPressed: () async {
                final label = await askValueLabel(context);
                if (label == null || !mounted) return;
                change(() {
                  r.setValues([...r.values, (label, '-')]);
                  picked++;
                });
              },
              icon: const Icon(Icons.add),
              label: const Text('Dodaj wartość'),
            ),
            const SizedBox(height: 8),
            chips(
              const {'C': 'pozytywna', 'NC': 'negatywna'},
              r.get('ocena'),
              (v) => r.set('ocena', v),
            ),
          ]),
        addButton('Dodaj pomiar', (id) => addOtherRow(p, id)),
      ],
      'cables' => [
        if (wide && cableRows(p).isNotEmpty)
          grid(cableRows(p))
        else
          for (final (i, r) in cableRows(p).indexed) cable(i + 1, r),
        addButton('Dodaj kabel', (id) => addCableRow(p, id)),
      ],
      final survey => [
        if (wide && machineRows(p, survey).isNotEmpty)
          grid(machineRows(p, survey))
        else
          for (final (i, r) in machineRows(p, survey).indexed)
            machine(i + 1, r),
        addButton(
          'Dodaj: ${rowNames[survey]!.toLowerCase()}',
          (id) => addMachineRow(p, survey, id),
        ),
      ],
    },
  );
}

/// Nazwa nowej wartości, najlepiej z jednostką, np. „ρ [Ωm]”.
Future<String?> askValueLabel(BuildContext context) async {
  final text = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Nazwa wartości i jednostka'),
      content: TextField(
        controller: text,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'np. Długość [m]'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Anuluj'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            text.text.replaceAll(RegExp('[;:]'), ' ').trim(),
          ),
          child: const Text('Dodaj'),
        ),
      ],
    ),
  );
  text.dispose();
  return result == null || result.isEmpty ? null : result;
}
