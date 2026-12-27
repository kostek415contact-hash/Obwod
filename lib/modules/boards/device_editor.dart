import 'package:flutter/material.dart';

import '../protocols/protocols.dart';
import '../sync/presence.dart';
import 'boards.dart';

/// Jeden aparat. Zwraca (aparat, czy od razu dodać następny) albo null.
class DeviceEditor extends StatefulWidget {
  const DeviceEditor(
    this.board,
    this.device, {
    super.key,
    this.isNew = false,
    this.presence,
  });
  final Board board;
  final Device device;
  final bool isNew;
  final EditPresence? presence;
  @override
  State<DeviceEditor> createState() => _DeviceEditorState();
}

class _DeviceEditorState extends State<DeviceEditor> {
  /// Kopia: wyjście bez zapisu niczego nie zmienia.
  late final d = Device.fromJson(widget.device.toJson());
  late final amps = TextEditingController(text: formatNumber(d.amps));
  String? error;

  @override
  void dispose() {
    amps.dispose();
    super.dispose();
  }

  Widget text(String label, String value, ValueChanged<String> set) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      initialValue: value,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => set(v.trim()),
    ),
  );

  Widget chips<T>(
    String label,
    Map<T, String> options,
    T selected,
    ValueChanged<T> set,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (label.isNotEmpty) Text(label),
        for (final o in options.entries)
          ChoiceChip(
            label: Text(o.value),
            selected: o.key == selected,
            onSelected: (_) => setState(() {
              error = null;
              set(o.key);
            }),
          ),
      ],
    ),
  );

  void save(bool next) {
    d.amps = parseNumber(amps.text);
    // typu RCD nie zgadujemy: od niego zależy ocena pomiaru
    if (d.hasRcd && (d.rcdMa == null || d.rcdType.isEmpty)) {
      setState(() => error = 'Wybierz prąd różnicowy i typ RCD.');
      return;
    }
    if (!d.hasRcd) {
      d
        ..rcdMa = null
        ..rcdType = ''
        ..selective = false;
    }
    if (d.kind != 'mcb') d.rcdId = null;
    Navigator.pop(context, (d, next));
  }

  @override
  Widget build(BuildContext context) {
    final marks = widget.board.labels;
    final rcds = widget.board.ordered
        .where((x) => x.kind == 'rcd' && x.id != d.id)
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.isNew ? 'Nowy aparat' : 'Aparat')),
      body: Column(
        children: [
          if (widget.presence case final presence?) EditBanner(presence),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  chips('', deviceKinds, d.kind, (v) => d.kind = v),
                  text(
                    d.isCircuit ? 'Nazwa obwodu' : 'Opis',
                    d.name,
                    (v) => d.name = v,
                  ),
                  if (d.isCircuit)
                    chips(
                      'Charakterystyka',
                      {'B': 'B', 'C': 'C', 'D': 'D'},
                      d.type,
                      (v) => d.type = v,
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      controller: amps,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Prąd znamionowy In [A]',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final a in [6, 10, 16, 20, 25, 32, 40, 63])
                        ActionChip(
                          label: Text('$a'),
                          onPressed: () => setState(() => amps.text = '$a'),
                        ),
                    ],
                  ),
                  chips(
                    'Bieguny',
                    {1: '1P', 2: '2P', 3: '3P', 4: '4P'},
                    d.poles,
                    (v) => d.poles = v,
                  ),
                  if (d.hasRcd) ...[
                    chips<int?>(
                      'IΔn',
                      {10: '10 mA', 30: '30 mA', 100: '100 mA', 300: '300 mA'},
                      d.rcdMa,
                      (v) => d.rcdMa = v,
                    ),
                    chips(
                      'Typ',
                      {for (final t in rcdTypes) t: t},
                      d.rcdType,
                      (v) => d.rcdType = v,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Selektywny (S)'),
                      value: d.selective,
                      onChanged: (v) => setState(() => d.selective = v),
                    ),
                  ],
                  if (d.kind == 'mcb' && rcds.isNotEmpty)
                    chips<String?>(
                      'Za różnicówką',
                      {null: 'brak', for (final r in rcds) r.id: marks[r.id]!},
                      d.rcdId,
                      (v) => d.rcdId = v,
                    ),
                  if (d.isCircuit)
                    text('Przewód, np. 3×2,5', d.cable, (v) => d.cable = v),
                  text('Uwagi', d.note, (v) => d.note = v),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => save(false),
                          child: const Text('Zapisz'),
                        ),
                      ),
                      if (widget.isNew) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => save(true),
                            child: const Text('Zapisz i następny'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
