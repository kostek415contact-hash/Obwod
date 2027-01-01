import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/ui/point_panel.dart';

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
    this.onProtection,
    this.footer = const [],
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

  /// Okienko wyłącznika i RCD.
  final void Function(Circuit, bool rcd)? onProtection;
  final List<Widget> footer;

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
                '${c.rcdTimeText.isEmpty ? 'brak czasu' : '${c.rcdTimeText} ms'}',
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
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text([_reading(c, a), ...a.problems].join(', ')),
            if (marked == null && onProtection != null)
              Wrap(
                spacing: 6,
                children: [
                  if (!rcdOnly(c))
                    OutlinedButton(
                      onPressed: () => onProtection!(c, false),
                      child: Text(breakerLabel(c)),
                    ),
                  OutlinedButton(
                    onPressed: () => onProtection!(c, true),
                    child: Text('RCD: ${rcdCell(p, c)}'),
                  ),
                ],
              ),
          ],
        ),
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
      itemCount: header.length + rows.length + footer.length,
      itemBuilder: (context, i) {
        if (i < header.length) return header[i];
        if (i >= header.length + rows.length) {
          return footer[i - header.length - rows.length];
        }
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
