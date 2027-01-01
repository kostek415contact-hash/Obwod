import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';

const _kinds = ['Gniazdo', 'Oświetlenie', 'Płyta', 'Piekarnik', 'Pralka'];
const _breakers = [('B', 10), ('B', 16), ('B', 20), ('C', 16), ('C', 20)];
const _currents = [10, 30, 100, 300];

/// Dodawanie punktów bez zamykania okna. Zwraca true, gdy użytkownik woli
/// wypełnić jeden punkt we wszystkich polach.
Future<bool> quickAdd(
  BuildContext context,
  Protocol p,
  void Function(VoidCallback) change, {
  String level = '',
  String room = '',
}) async =>
    await showSheet<bool>(context, (_) => _QuickAdd(p, change, level, room)) ??
    false;

class _QuickAdd extends StatefulWidget {
  const _QuickAdd(this.p, this.change, this.level, this.room);
  final Protocol p;
  final void Function(VoidCallback) change;
  final String level, room;

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  late final Circuit? last = lastAt(
    widget.p.circuits,
    widget.level,
    widget.room,
  );
  late final floor = TextEditingController(
    text: (Circuit()..level = widget.level).floor,
  );
  late final room = TextEditingController(
    text: widget.room.isNotEmpty ? widget.room : last?.room ?? '',
  );
  final own = TextEditingController(), ownAmps = TextEditingController();

  String kind = _kinds.first;
  bool ownKind = false, ownBreaker = false, newCircuit = true;
  int count = 1, phases = 1, rcdMa = 30;
  String type = 'B', rcdType = 'AC';
  double? amps = 16;
  late RcdChoice rcd = source == null ? RcdChoice.none : RcdChoice.same;
  final added = <String>[];

  /// Budynek zostaje z gałęzi, z której otwarto okno.
  String get level =>
      (Circuit()
            ..building = (Circuit()..level = widget.level).building
            ..floor = floor.text.trim())
          .level;

  Circuit? get source =>
      rcdSourceAt(widget.p.circuits, level, room.text.trim());

  @override
  void dispose() {
    for (final t in [floor, room, own, ownAmps]) {
      t.dispose();
    }
    super.dispose();
  }

  List<Circuit>? get batch {
    final name = ownKind ? own.text.trim() : kind;
    final current = ownBreaker ? parseNumber(ownAmps.text) : amps;
    if (name.isEmpty || current == null) return null;
    return buildBatch(
      widget.p.circuits,
      kind: name,
      count: count,
      level: level,
      room: room.text.trim(),
      type: type,
      amps: current,
      phases: phases,
      newCircuit: newCircuit,
      rcd: rcd == RcdChoice.same && source == null ? RcdChoice.none : rcd,
      rcdMa: rcdMa,
      rcdType: rcdType,
    );
  }

  void add() {
    final points = batch;
    if (points == null) return;
    widget.change(() => widget.p.circuits.addAll(points));
    setState(() {
      added.addAll([for (final c in points) c.name]);
      // nowa różnicówka dodana raz, kolejne punkty stoją za nią
      if (rcd == RcdChoice.fresh) rcd = RcdChoice.same;
    });
  }

  Widget choice(String label, bool on, VoidCallback pick) => ChoiceChip(
    label: Text(label),
    selected: on,
    onSelected: (_) => setState(pick),
  );

  Widget row(String title, List<Widget> chips) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 6, children: chips),
      ],
    ),
  );

  Widget field(TextEditingController c, String label) => TextField(
    controller: c,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {}),
    onSubmitted: (_) => add(),
  );

  @override
  Widget build(BuildContext context) {
    final next = batch;
    final old = source;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.enter): add},
      child: Focus(
        autofocus: true,
        child: SheetFrame(
          title: 'Dodaj punkty',
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Zamknij'),
            ),
            mainButton(
              context,
              next == null ? 'Dodaj' : 'Dodaj (${next.length})',
              add,
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (added.isNotEmpty) Text('Dodane: ${added.join(', ')}'),
              row('Co', [
                for (final k in _kinds)
                  choice(k, !ownKind && kind == k, () {
                    kind = k;
                    ownKind = false;
                  }),
                choice('Inne…', ownKind, () => ownKind = true),
              ]),
              if (ownKind) field(own, 'Nazwa'),
              Row(
                children: [
                  const Expanded(child: Text('Ile sztuk')),
                  IconButton.outlined(
                    tooltip: 'Mniej',
                    onPressed: count > 1 ? () => setState(() => count--) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'Więcej',
                    onPressed: count < 30
                        ? () => setState(() => count++)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              row('Wyłącznik (zabezpieczenie)', [
                for (final (t, a) in _breakers)
                  choice('$t$a', !ownBreaker && type == t && amps == a, () {
                    type = t;
                    amps = a.toDouble();
                    ownBreaker = false;
                  }),
                choice('Inny…', ownBreaker, () => ownBreaker = true),
              ]),
              if (ownBreaker) ...[
                row('Charakterystyka', [
                  for (final t in protectionTypes.entries)
                    if (t.key != 'inne')
                      choice(t.value, type == t.key, () => type = t.key),
                ]),
                field(ownAmps, 'In [A]'),
              ],
              row('Zasilanie', [
                choice('1-fazowe', phases == 1, () => phases = 1),
                choice('3-fazowe', phases == 3, () => phases = 3),
              ]),
              row('Różnicówka (RCD)', [
                if (old != null)
                  choice(
                    'Ta sama: ${old.rcdMa} mA, typ ${old.rcdType}',
                    rcd == RcdChoice.same,
                    () => rcd = RcdChoice.same,
                  ),
                choice(
                  'Nowa',
                  rcd == RcdChoice.fresh,
                  () => rcd = RcdChoice.fresh,
                ),
                choice(
                  'Brak',
                  rcd == RcdChoice.none ||
                      (rcd == RcdChoice.same && old == null),
                  () => rcd = RcdChoice.none,
                ),
              ]),
              if (rcd == RcdChoice.fresh) ...[
                row('Prąd IΔn', [
                  for (final ma in _currents)
                    choice('$ma mA', rcdMa == ma, () => rcdMa = ma),
                ]),
                row('Typ', [
                  for (final t in ['AC', 'A', 'F', 'B', 'B+'])
                    choice(t, rcdType == t, () => rcdType = t),
                ]),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: field(floor, 'Piętro')),
                  const SizedBox(width: 10),
                  Expanded(child: field(room, 'Pomieszczenie')),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Nowy obwód (osobny pomiar izolacji)'),
                value: newCircuit,
                onChanged: (v) => setState(() => newCircuit = v ?? true),
              ),
              if (next != null)
                Text(
                  'Pojawią się: ${next.map((c) => c.name).join(', ')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Jeden punkt: wszystkie pola'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
