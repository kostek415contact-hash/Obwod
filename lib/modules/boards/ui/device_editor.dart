import 'package:flutter/material.dart';

import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/sync/data/presence.dart';
import 'package:obwod/modules/boards/data/boards.dart';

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
  late final maker = TextEditingController(text: d.maker);
  late final model = TextEditingController(text: d.model);
  late final cable = TextEditingController(text: d.cable);
  late bool aluminium = d.cable.endsWith(' Al');
  String? error;

  @override
  void dispose() {
    amps.dispose();
    maker.dispose();
    model.dispose();
    cable.dispose();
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

  /// Pole tekstowe z podpowiedziami: wybranymi z listy lub już użytymi.
  Widget suggested(
    String label,
    TextEditingController controller,
    Iterable<String> options,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          autocorrect: false,
          textCapitalization: controller == maker
              ? TextCapitalization.words
              : TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final o in options)
              ChoiceChip(
                label: Text(o),
                selected: controller.text.trim() == o,
                onSelected: (_) => setState(() => controller.text = o),
              ),
          ],
        ),
      ],
    ),
  );

  void refit() => cable.text = fitCable(cable.text, d.poles, d.pen);

  Widget wiring() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Stara instalacja: bez osobnego PE'),
        subtitle: const Text('Wspólny przewód PEN'),
        value: d.pen,
        onChanged: (v) => setState(() {
          d.pen = v;
          refit();
        }),
      ),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final s in sections)
            () {
              final value =
                  '${cores(d.poles, d.pen)}×$s${aluminium ? ' Al' : ''}';
              return ChoiceChip(
                label: Text(value),
                selected: cable.text == value,
                onSelected: (_) => setState(() => cable.text = value),
              );
            }(),
          FilterChip(
            label: const Text('aluminium'),
            selected: aluminium,
            onSelected: (v) => setState(() {
              aluminium = v;
              final plain = cable.text.replaceFirst(RegExp(r' Al$'), '');
              if (plain.isNotEmpty) cable.text = v ? '$plain Al' : plain;
            }),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          controller: cable,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Przewód (z listy lub wpisz)',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      if (d.kind == 'rcbo' && d.pen ||
          d.kind == 'mcb' && d.pen && d.rcdId != null)
        Text(
          'RCD przed przewodem PEN: sprawdź układ instalacji.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );

  void save(bool next) {
    d.amps = d.kind == 'spd' ? null : parseNumber(amps.text);
    d
      ..maker = maker.text.trim()
      ..model = model.text.trim()
      ..cable = d.isCircuit ? cable.text.trim() : ''
      ..pen = d.isCircuit && d.pen
      ..spdClass = d.kind == 'spd' ? d.spdClass : '';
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
                  chips('', deviceKinds, d.kind, (v) {
                    // model poprzedniego wyłącznika nie pasuje do innego rodzaju
                    if (widget.isNew && v != d.kind) model.clear();
                    d.kind = v;
                  }),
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
                  if (d.kind != 'spd') ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextField(
                        controller: amps,
                        inputFormatters: decimalInput,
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
                          ChoiceChip(
                            label: Text('$a'),
                            selected: parseNumber(amps.text) == a,
                            onSelected: (_) => setState(() => amps.text = '$a'),
                          ),
                      ],
                    ),
                  ],
                  chips(
                    'Bieguny',
                    {1: '1P', 2: '2P', 3: '3P', 4: '4P'},
                    d.poles,
                    (v) {
                      d.poles = v;
                      refit();
                    },
                  ),
                  suggested('Producent', maker, {
                    for (final x in widget.board.devices)
                      if (x.maker.isNotEmpty) x.maker,
                    ...makers,
                  }),
                  suggested('Model, np. CLS6 albo S301', model, {
                    for (final x in widget.board.devices)
                      if (x.kind == d.kind &&
                          x.maker == maker.text.trim() &&
                          x.model.isNotEmpty)
                        x.model,
                  }),
                  if (d.kind == 'spd')
                    chips(
                      'Klasa',
                      spdClasses,
                      d.spdClass,
                      (v) => d.spdClass = v,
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
                  if (d.isCircuit) wiring(),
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
