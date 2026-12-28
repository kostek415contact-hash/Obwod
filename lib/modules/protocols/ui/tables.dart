import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rows.dart';
import 'package:obwod/core/data/database.dart';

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

  Widget earth(int number, EarthRow r) {
    final soil = p.forms['earth.soil'] ?? '';
    final auto = tableKp(r.asHorizontal ? 'poziomy' : r.get('typ'), soil);
    return frame(r, 'Uziom $number: nazwa lub miejsce', 'Usuń uziom $number', [
      const Text('Sposób wykonania'),
      const SizedBox(height: 4),
      chips(electrodes, r.get('typ'), (v) {
        r.set('typ', v);
        // nowy rodzaj: Kp znowu z tablicy
        r.set('kp', '');
        r.set('jak', '');
      }),
      if (r.get('typ') == 'fundamentowy') ...[
        const SizedBox(height: 6),
        const Text(
          'Tablica nie daje Kp dla uziomu fundamentowego. Wpisz własne albo '
          'przyjmij jak dla poziomego.',
          style: TextStyle(fontSize: 12),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Kp jak dla poziomego'),
            selected: r.asHorizontal,
            onSelected: (on) => change(() {
              r.set('jak', on ? '1' : '');
              r.set('kp', '');
              picked++;
            }),
          ),
        ),
      ],
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(child: field(r, 'r', 'RE [Ω]')),
          const SizedBox(width: 8),
          Expanded(
            child: field(r, 'kp', 'Kp', hint: auto.isEmpty ? null : auto),
          ),
          const SizedBox(width: 8),
          Expanded(child: field(r, 'ra', 'Ra [Ω]')),
        ],
      ),
      picks(r, 'ra', const ['10', '30', '100'], 'Ra'),
      result(
        r,
        r.corrected == null
            ? r.kp.isEmpty
                  ? 'Wybierz sposób wykonania i stan gruntu (pod uziomami) '
                        'albo wpisz Kp.'
                  : 'Kp ${r.kp}. Wpisz RE i Ra.'
            : 'R = RE × Kp (${r.kp}) = ${formatNumber(r.corrected)} Ω',
      ),
    ]);
  }

  Widget cable(int number, CableRow r) =>
      frame(r, 'Kabel $number: skąd – dokąd', 'Usuń kabel $number', [
        field(r, 'typ', 'Typ i przekrój', number: false),
        picks(r, 'typ', const ['YKY', 'YAKY', 'YDY', 'YDYp', 'N2XH', 'NA2XY']),
        const SizedBox(height: 4),
        chips(cableCores, r.get('zyly'), (v) => r.set('zyly', v)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: field(r, 'u', 'U próby [V]')),
            const SizedBox(width: 8),
            Expanded(child: field(r, 'ra', 'Ra [MΩ]')),
          ],
        ),
        picks(r, 'u', const ['500', '1000', '2500'], 'U'),
        const Text('Izolacja [MΩ], np. 500 lub >999'),
        const SizedBox(height: 6),
        readings(r),
        result(
          r,
          r.weakest.isEmpty
              ? 'Wpisz wyniki.'
              : 'Najsłabszy wynik: ${r.weakest} MΩ',
        ),
      ]);

  Widget machine(int number, MachineRow r) {
    final what = rowNames[r.survey]!;
    final motor = r.survey == 'motors';
    return frame(
      r,
      '$what $number: nazwa lub miejsce',
      'Usuń: ${what.toLowerCase()} $number',
      [
        chips(machineKinds[r.survey]!, r.kind, (v) {
          r.set('rodzaj', v);
          // nowy rodzaj: wartości znowu domyślne
          r
            ..set('ra', '')
            ..set('u', '');
        }),
        const SizedBox(height: 8),
        field(
          r,
          'typ',
          motor
              ? 'Typ i moc [kW]'
              : r.survey == 'transformers'
              ? 'Typ i moc [kVA]'
              : 'Producent i typ',
          number: false,
        ),
        if (motor) ...[
          const SizedBox(height: 8),
          chips(
            const {'odbiorcze': 'odbiorcze', 'okresowe': 'okresowe'},
            r.get('tryb').isEmpty ? 'odbiorcze' : r.get('tryb'),
            (v) => r
              ..set('tryb', v)
              ..set('ra', ''),
          ),
          if (r.get('tryb') == 'okresowe') ...[
            const SizedBox(height: 8),
            field(r, 'un', 'Napięcie znamionowe [V]', hint: '400'),
            picks(r, 'un', const ['230', '400', '690'], 'Un'),
          ],
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: field(r, 'u', 'U próby [V]', hint: r.voltage)),
            const SizedBox(width: 8),
            Expanded(
              child: field(
                r,
                'ra',
                'Ra [MΩ]',
                hint: r.suggested.isEmpty ? null : r.suggested,
              ),
            ),
          ],
        ),
        picks(r, 'u', const ['500', '1000', '2500'], 'U'),
        const Text('Izolacja [MΩ], np. 500 lub >999'),
        const SizedBox(height: 6),
        readings(r),
        result(
          r,
          r.required.isEmpty
              ? 'Wpisz wartość wymaganą (z dokumentacji producenta).'
              : r.weakest.isEmpty
              ? 'Wpisz wyniki.'
              : 'Najsłabszy wynik: ${r.weakest} MΩ',
        ),
      ],
    );
  }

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
      'cables' => [
        for (final (i, r) in cableRows(p).indexed) cable(i + 1, r),
        addButton('Dodaj kabel', (id) => addCableRow(p, id)),
      ],
      final survey => [
        for (final (i, r) in machineRows(p, survey).indexed) machine(i + 1, r),
        addButton(
          'Dodaj: ${rowNames[survey]!.toLowerCase()}',
          (id) => addMachineRow(p, survey, id),
        ),
      ],
    },
  );
}
