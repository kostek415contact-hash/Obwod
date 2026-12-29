import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';

typedef _Place = ({String building, String? floor, String? room});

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
  _Place? chosen;

  Iterable<Circuit> inPlace(_Place at) => widget.p.ordered.where(
    (c) =>
        c.building == at.building &&
        (at.floor == null || c.floor == at.floor) &&
        (at.room == null || c.room == at.room),
  );

  Widget node(_Place at, String label, double indent) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.only(left: 12 + indent, right: 12),
    selected: at == chosen,
    title: Text(label),
    trailing: Text('${inPlace(at).length}'),
    onTap: () => setState(() => chosen = at),
  );

  Future<void> rename(_Place at) async {
    final (label, old) = at.room != null
        ? ('Pomieszczenie', at.room!)
        : at.floor != null
        ? ('Piętro / część budynku', at.floor!)
        : ('Budynek', at.building);
    final v = await askFields(context, 'Zmień nazwę', {label: old});
    if (v == null || !mounted) return;
    final name = v[0].trim();
    final points = inPlace(at).toList();
    widget.change(() {
      for (final c in points) {
        if (at.room != null) {
          c.room = name;
        } else if (at.floor != null) {
          c.floor = name;
        } else {
          c.building = name;
        }
      }
    });
    setState(() {
      chosen = at.room != null
          ? (building: at.building, floor: at.floor, room: name)
          : at.floor != null
          ? (building: at.building, floor: name, room: null)
          : (building: name, floor: null, room: null);
    });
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
    final buildings = {for (final c in points) c.building};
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
                if (points.isEmpty)
                  const Text('Nie ma jeszcze punktów. Dodaj pierwszą serię.'),
                for (final b in buildings) ...[
                  node(
                    (building: b, floor: null, room: null),
                    b.isEmpty ? 'Obiekt' : b,
                    0,
                  ),
                  for (final f in {
                    for (final c in points)
                      if (c.building == b) c.floor,
                  }) ...[
                    node(
                      (building: b, floor: f, room: null),
                      f.isEmpty ? 'Bez piętra' : f,
                      16,
                    ),
                    for (final r in {
                      for (final c in points)
                        if (c.building == b && c.floor == f) c.room,
                    })
                      node(
                        (building: b, floor: f, room: r),
                        r.isEmpty ? 'Bez pomieszczenia' : r,
                        32,
                      ),
                  ],
                ],
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => series('', ''),
                  child: const Text('Nowe pomieszczenie z punktami'),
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
                          OutlinedButton(
                            onPressed: () => rename(at),
                            child: const Text('Zmień nazwę'),
                          ),
                          FilledButton(
                            onPressed: () => series(
                              shown.firstOrNull?.level ?? '',
                              at.room ?? '',
                            ),
                            child: const Text('Dodaj serię tutaj'),
                          ),
                        ],
                      ),
                      [
                        for (final c in shown)
                          ListTile(
                            dense: true,
                            title: Text(c.name.isEmpty ? 'bez nazwy' : c.name),
                            subtitle: Text(
                              [
                                c.symbol,
                                c.floor,
                                c.room,
                              ].where((s) => s.isNotEmpty).join(' · '),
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
