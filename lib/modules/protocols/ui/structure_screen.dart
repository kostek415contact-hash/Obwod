import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/places.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';

/// Budynki, piętra i pomieszczenia protokołu. Zmiana nazwy dotyczy wszystkich
/// punktów w wybranym miejscu; miejsce istnieje, dopóki ma punkty.
class StructureScreen extends StatefulWidget {
  const StructureScreen(
    this.p, {
    required this.change,
    required this.onSeries,
    super.key,
  });
  final Protocol p;
  final void Function(VoidCallback) change;
  final Future<void> Function(String floor, String room) onSeries;

  @override
  State<StructureScreen> createState() => _StructureScreenState();
}

class _StructureScreenState extends State<StructureScreen> {
  Place? chosen;

  Iterable<Circuit> inPlace(Place at) => widget.p.ordered.where(
    (c) =>
        c.building == at.building &&
        (at.floor == null || c.floor == at.floor) &&
        (at.room == null || c.room == at.room),
  );

  /// Przeciągnięty punkt trafia do pomieszczenia, pomieszczenie na piętro,
  /// a piętro do budynku.
  bool accepts(Place at, Object data) => switch (data) {
    Circuit _ => at.room != null,
    Place(room: != null, :final building, :final floor) =>
      at.room == null &&
          at.floor != null &&
          (at.building != building || at.floor != floor),
    Place(floor: != null, :final building) =>
      at.floor == null && at.building != building,
    _ => false,
  };

  void drop(Place at, Object data) {
    widget.change(() {
      if (data is Circuit) {
        data
          ..building = at.building
          ..floor = at.floor!
          ..room = at.room!;
      } else if (data is Place) {
        movePlace(widget.p, data, (
          building: at.building,
          floor: at.floor,
          room: null,
        ));
      }
    });
    setState(() => chosen = at);
  }

  Widget dragged(Object data, String label, Widget child) => Draggable<Object>(
    data: data,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: Material(
      elevation: 4,
      child: Padding(padding: const EdgeInsets.all(8), child: Text(label)),
    ),
    child: child,
  );

  Widget node(Place at, String label, double indent) {
    final tile = DragTarget<Object>(
      onWillAcceptWithDetails: (d) => accepts(at, d.data),
      onAcceptWithDetails: (d) => drop(at, d.data),
      builder: (context, over, _) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.only(left: 12 + indent, right: 12),
        selected: at == chosen,
        tileColor: over.isEmpty
            ? null
            : Theme.of(context).colorScheme.secondaryContainer,
        title: Text(label),
        trailing: Text('${inPlace(at).length}'),
        onTap: () => setState(() => chosen = at),
      ),
    );
    return at.floor == null ? tile : dragged(at, label, tile);
  }

  Future<void> addPlace(Place? at, {required int level}) async {
    final label = const ['Budynek', 'Piętro / część budynku', 'Pomieszczenie'];
    final v = await askFields(context, 'Nowe miejsce', {
      label[level]: '',
    }, validate: (v) => v[0].trim().isEmpty ? 'Podaj nazwę.' : null);
    if (v == null || !mounted) return;
    final name = v[0].trim();
    final Place made = switch (level) {
      0 => (building: name, floor: null, room: null),
      1 => (building: at?.building ?? '', floor: name, room: null),
      _ => (building: at?.building ?? '', floor: at?.floor ?? '', room: name),
    };
    widget.change(() => savePlace(widget.p, made));
    setState(() => chosen = made);
  }

  Future<void> rename(Place at) async {
    final (label, old) = at.room != null
        ? ('Pomieszczenie', at.room!)
        : at.floor != null
        ? ('Piętro / część budynku', at.floor!)
        : ('Budynek', at.building);
    final v = await askFields(context, 'Zmień nazwę', {label: old});
    if (v == null || !mounted) return;
    final name = v[0].trim();
    final to = at.room != null
        ? (building: at.building, floor: at.floor, room: name)
        : at.floor != null
        ? (building: at.building, floor: name, room: null)
        : (building: name, floor: null, room: null);
    widget.change(() => movePlace(widget.p, at, to));
    setState(() => chosen = to);
  }

  void remove(Place at) {
    widget.change(() => removePlace(widget.p, at));
    setState(() => chosen = null);
  }

  Future<void> series(String floor, String room) async {
    await widget.onSeries(floor, room);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.p.ordered;
    final at = chosen;
    final shown = at == null ? const <Circuit>[] : inPlace(at).toList();
    final places = <Place>[
      for (final c in points)
        (building: c.building, floor: c.floor, room: c.room),
      ...savedPlaces(widget.p),
    ];
    final buildings = {for (final x in places) x.building};
    return Scaffold(
      appBar: AppBar(title: const Text('Struktura obiektu')),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 340,
            child: ListView(
              padding: const EdgeInsets.all(8),
              children: [
                if (places.isEmpty)
                  const Text('Nie ma jeszcze punktów. Dodaj pierwszą serię.'),
                for (final b in buildings) ...[
                  node(
                    (building: b, floor: null, room: null),
                    b.isEmpty ? 'Obiekt' : b,
                    0,
                  ),
                  for (final f in {
                    for (final x in places)
                      if (x.building == b) ?x.floor,
                  }) ...[
                    node(
                      (building: b, floor: f, room: null),
                      f.isEmpty ? 'Bez piętra' : f,
                      16,
                    ),
                    for (final r in {
                      for (final x in places)
                        if (x.building == b && x.floor == f) ?x.room,
                    })
                      node(
                        (building: b, floor: f, room: r),
                        r.isEmpty ? 'Bez pomieszczenia' : r,
                        32,
                      ),
                  ],
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (level, label) in const [
                      '+ Budynek',
                      '+ Piętro',
                      '+ Pomieszczenie',
                    ].indexed)
                      OutlinedButton(
                        onPressed: () => addPlace(at, level: level),
                        child: Text(label),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: at == null
                ? const Center(child: Text('Wybierz miejsce po lewej.'))
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Section(
                      'Punkty: ${shown.length}',
                      action: Wrap(
                        spacing: 8,
                        children: [
                          if (shown.isEmpty)
                            OutlinedButton(
                              onPressed: () => remove(at),
                              child: const Text('Usuń puste'),
                            ),
                          OutlinedButton(
                            onPressed: () => rename(at),
                            child: const Text('Zmień nazwę'),
                          ),
                          FilledButton(
                            onPressed: () => series(
                              (Circuit()
                                    ..building = at.building
                                    ..floor =
                                        at.floor ??
                                        shown.firstOrNull?.floor ??
                                        '')
                                  .level,
                              at.room ?? '',
                            ),
                            child: const Text('Dodaj serię tutaj'),
                          ),
                        ],
                      ),
                      [
                        for (final c in shown)
                          dragged(
                            c,
                            c.name.isEmpty ? 'bez nazwy' : c.name,
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.drag_indicator),
                              title: Text(
                                c.name.isEmpty ? 'bez nazwy' : c.name,
                              ),
                              subtitle: Text(
                                [
                                  c.symbol,
                                  c.floor,
                                  c.room,
                                ].where((s) => s.isNotEmpty).join(' · '),
                              ),
                            ),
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
