import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_list.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';

/// Zakładka pomiarów: na dużym ekranie drzewo i tabela, na telefonie lista
/// punktów pogrupowana tak jak drzewo.
class Measurements extends StatefulWidget {
  const Measurements(
    this.p, {
    required this.change,
    required this.onEdit,
    required this.onSeries,
    required this.onAdd,
    required this.onDuplicate,
    required this.onRemove,
    required this.imports,
    super.key,
  });
  final Protocol p;
  final void Function(VoidCallback) change;
  final void Function(Circuit) onEdit, onDuplicate, onRemove;
  final void Function(String floor, String room) onSeries, onAdd;

  /// Przyciski wczytywania z rozdzielnicy i miernika.
  final List<Widget> imports;

  @override
  State<Measurements> createState() => _MeasurementsState();
}

class _MeasurementsState extends State<Measurements> {
  Test test = Test.loop;

  /// Wybrana gałąź drzewa; null to wszystko.
  String? floor, room;

  bool shows(CircuitGroup g) =>
      (floor == null || g.floor == floor) && (room == null || g.room == room);

  Widget node(String label, int count, String? f, String? r, double indent) =>
      ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: EdgeInsets.only(left: 12 + indent, right: 12),
        selected: floor == f && room == r,
        title: Text(label),
        trailing: Text('$count'),
        onTap: () => setState(() {
          floor = f;
          room = r;
        }),
      );

  Widget tree(List<CircuitGroup> groups) {
    final floors = {for (final g in groups) g.floor};
    return ListView(
      children: [
        node('Wszystkie punkty', widget.p.circuits.length, null, null, 0),
        for (final f in floors) ...[
          if (f.isNotEmpty)
            node(
              f,
              groups
                  .where((g) => g.floor == f)
                  .fold(0, (s, g) => s + g.circuits.length),
              f,
              null,
              8,
            ),
          for (final g in groups.where((g) => g.floor == f))
            node(
              g.room.isEmpty ? 'Bez pomieszczenia' : g.room,
              g.circuits.length,
              g.floor,
              g.room,
              f.isEmpty ? 8 : 24,
            ),
        ],
      ],
    );
  }

  Widget toolbar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final t in Test.values)
          ChoiceChip(
            label: Text(t.label),
            selected: test == t,
            onSelected: (_) => setState(() => test = t),
          ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: () => widget.onSeries(floor ?? '', room ?? ''),
          icon: const Icon(Icons.playlist_add),
          label: const Text('Seria'),
        ),
        ...widget.imports,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final groups = groupCircuits(p.circuits);
    // wybrana gałąź mogła zniknąć po zmianie nazwy albo usunięciu
    if (floor != null && !groups.any(shows)) floor = room = null;
    final numbers = {for (final (i, c) in p.ordered.indexed) c.id: i + 1};
    final summary = Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Text(
        'Punkty: ${p.circuits.length}. Ocena: ${p.verdict.label}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
    );
    return LayoutBuilder(
      builder: (context, size) {
        final visible = groups.where(shows).toList();
        if (size.maxWidth < 900) {
          return CircuitList(
            p,
            groups,
            test,
            numbers: numbers,
            header: [toolbar(), summary],
            onEdit: widget.onEdit,
            onAdd: widget.onAdd,
            onDuplicate: widget.onDuplicate,
            onRemove: widget.onRemove,
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 240, child: tree(groups)),
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  toolbar(),
                  summary,
                  Expanded(
                    child: CircuitTable(
                      p,
                      visible,
                      test,
                      numbers: numbers,
                      change: widget.change,
                      onEdit: widget.onEdit,
                      onDuplicate: widget.onDuplicate,
                      onRemove: widget.onRemove,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
