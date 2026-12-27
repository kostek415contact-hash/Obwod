import 'package:flutter/material.dart';

import 'protocols.dart';
import 'protocols_screen.dart';

/// Pomiary jednego obwodu z oceną na bieżąco.
class CircuitEditor extends StatefulWidget {
  const CircuitEditor(this.protocol, this.circuit, {super.key});
  final Protocol protocol;
  final Circuit circuit;
  @override
  State<CircuitEditor> createState() => _CircuitEditorState();
}

class _CircuitEditorState extends State<CircuitEditor> {
  /// Kopia: wyjście bez zapisu niczego nie zmienia.
  late final c = Circuit.fromJson(widget.circuit.toJson());

  Widget text(String label, String value, ValueChanged<String> set) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextFormField(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => setState(() => set(v.trim())),
    ),
  );

  Widget number(String label, double? value, ValueChanged<double?> set) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          key: ValueKey(label),
          initialValue: formatNumber(value, 3),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) => v!.trim().isEmpty || parseNumber(v) != null
              ? null
              : 'To nie jest liczba',
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          onChanged: (v) => setState(() => set(parseNumber(v))),
        ),
      );

  Widget chips<T>(
    String label,
    Map<T, String> options,
    T selected,
    ValueChanged<T> set,
  ) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label),
        for (final o in options.entries)
          ChoiceChip(
            label: Text(o.value),
            selected: o.key == selected,
            onSelected: (_) => setState(() => set(o.key)),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final a = widget.protocol.assessCircuit(c);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Obwód'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, c),
            child: const Text('Zapisz'),
          ),
        ],
      ),
      body: Column(
        children: [
          ListTile(
            leading: Icon(
              verdictIcon(a.verdict),
              color: verdictColor(a.verdict),
            ),
            title: Text('Ocena: ${a.verdict.label}'),
            subtitle: Text(
              [
                if (a.zsMax != null)
                  'Zs dopuszczalna ${formatNumber(a.zsMax, 3)} Ω',
                ...a.problems,
              ].join(', '),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  text('Nazwa obwodu', c.name, (v) => c.name = v),
                  chips(
                    'Zabezpieczenie',
                    {'B': 'B', 'C': 'C', 'D': 'D', 'inne': 'inne'},
                    c.type,
                    (v) => c.type = v,
                  ),
                  if (tripFactors.containsKey(c.type))
                    number('In [A]', c.amps, (v) => c.amps = v)
                  else
                    number('Prąd wyłączający Ia [A]', c.ia, (v) => c.ia = v),
                  number('Pętla zwarcia Zs [Ω]', c.zs, (v) => c.zs = v),
                  chips(
                    'Napięcie próby izolacji',
                    {250: '250 V', 500: '500 V', 1000: '1000 V'},
                    c.testVoltage,
                    (v) => c.testVoltage = v,
                  ),
                  number('Izolacja Riso [MΩ]', c.riso, (v) => c.riso = v),
                  number('Ciągłość PE [Ω]', c.pe, (v) => c.pe = v),
                  chips<int?>(
                    'RCD',
                    {
                      null: 'brak',
                      10: '10 mA',
                      30: '30 mA',
                      100: '100 mA',
                      300: '300 mA',
                    },
                    c.rcdMa,
                    (v) => c.rcdMa = v,
                  ),
                  if (c.hasRcd) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Selektywny (S)'),
                      value: c.selective,
                      onChanged: (v) => setState(() => c.selective = v),
                    ),
                    number(
                      'Czas zadziałania przy IΔn [ms]',
                      c.rcdTime,
                      (v) => c.rcdTime = v,
                    ),
                    number(
                      'Prąd zadziałania [mA]',
                      c.rcdTrip,
                      (v) => c.rcdTrip = v,
                    ),
                  ],
                  text('Uwagi do obwodu', c.note, (v) => c.note = v),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
