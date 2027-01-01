import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

/// Punkty na telefonie, pod nagłówkami pięter i pomieszczeń.
class CircuitList extends StatelessWidget {
  const CircuitList(
    this.p,
    this.groups,
    this.test, {
    required this.numbers,
    required this.header,
    required this.onEdit,
    required this.onAdd,
    required this.onDuplicate,
    required this.onRemove,
    this.marked,
    this.onMark,
    super.key,
  });
  final Protocol p;
  final List<CircuitGroup> groups;
  final Test test;
  final Map<String, int> numbers;
  final List<Widget> header;
  final void Function(Circuit) onEdit, onDuplicate, onRemove;
  final void Function(String floor, String room) onAdd;
  final Set<String>? marked;
  final void Function(Circuit)? onMark;

  String _reading(Circuit c, Assessment a) => switch (test) {
    Test.loop =>
      c.zs == null
          ? 'Zs: brak'
          : 'Zs ${formatNumber(c.zs)} / ${formatNumber(a.zsMax, 3)} Ω'
                '${c.zs == 0 ? '' : ', Ik ${formatNumber(c.shortCurrent(p.u0), 0)} A'}',
    Test.rcd =>
      !c.hasRcd
          ? 'bez RCD'
          : c.rcdShared
          ? 'RCD ${c.rcdMa} mA ${c.rcdType}, badany w innym punkcie'
          : 'RCD ${c.rcdMa} mA ${c.rcdType}, '
                '${c.rcdTime == null ? 'brak czasu' : '${formatNumber(c.rcdTime, 0)} ms'}',
    Test.insulation =>
      c.isoShared
          ? 'izolacja mierzona w innym punkcie'
          : c.iso.isEmpty
          ? (c.riso == null ? 'izolacja: brak' : '${formatNumber(c.riso)} MΩ')
          : [for (final e in c.iso.entries) '${e.key} ${e.value}'].join('  '),
    Test.continuity =>
      c.pe == null ? 'ciągłość: brak' : 'R PE ${formatNumber(c.pe)} Ω',
  };

  Widget _card(Circuit c) {
    final a = p.assessCircuit(c);
    final verdict = test.verdict(p, c);
    return Card(
      child: ListTile(
        leading: marked != null
            ? Checkbox(
                value: marked!.contains(c.id),
                onChanged: (_) => onMark?.call(c),
              )
            : verdict == null
            ? const Icon(Icons.remove)
            : Icon(verdictIcon(verdict), color: verdictColor(verdict)),
        title: Text('${numbers[c.id]}. ${c.name.isEmpty ? 'Punkt' : c.name}'),
        subtitle: Text([_reading(c, a), ...a.problems].join(', ')),
        onTap: () => marked == null ? onEdit(c) : onMark?.call(c),
        onLongPress: () => onMark?.call(c),
        trailing: PopupMenuButton<void Function(Circuit)>(
          onSelected: (action) => action(c),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: onDuplicate,
              child: const Text('Powiel bez wyników'),
            ),
            PopupMenuItem(value: onRemove, child: const Text('Usuń punkt')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Object>[
      for (final g in groups) ...[g, ...g.circuits],
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 88),
      itemCount: header.length + rows.length,
      itemBuilder: (context, i) {
        if (i < header.length) return header[i];
        final row = rows[i - header.length];
        if (row is Circuit) return _card(row);
        final g = row as CircuitGroup;
        final name = placeName(g.floor, g.room);
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 0, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name.isEmpty ? 'Obiekt' : name,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add),
                tooltip: 'Dodaj punkt tutaj',
                onPressed: () => onAdd(g.floor, g.room),
              ),
            ],
          ),
        );
      },
    );
  }
}
