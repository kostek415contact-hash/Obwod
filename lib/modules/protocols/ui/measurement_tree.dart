import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';

/// Drzewo dokumentu: badania, pod wybranym piętra i pomieszczenia.
class MeasurementTree extends StatelessWidget {
  const MeasurementTree(
    this.p,
    this.groups, {
    required this.test,
    required this.floor,
    required this.room,
    required this.pictures,
    required this.onSelect,
    required this.onPictures,
    required this.onData,
    super.key,
  });
  final Protocol p;
  final List<CircuitGroup> groups;
  final Test test;
  final String? floor, room;
  final int pictures;
  final void Function(Test test, String? floor, String? room) onSelect;
  final VoidCallback onPictures, onData;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    Widget node(
      String label, {
      required double indent,
      required VoidCallback onTap,
      Test? of,
      Iterable<Circuit> points = const [],
      String? count,
      bool selected = false,
    }) {
      // liczymy punkty, których dane badanie dotyczy
      final relevant = switch (of) {
        null => const <Circuit>[],
        Test.rcd => points.where((c) => c.testsRcd).toList(),
        Test.continuity => points.where((c) => c.pe != null).toList(),
        Test.insulation => points.where((c) => !c.isoShared).toList(),
        Test.loop => points.where((c) => !(c.noLoop && c.zs == null)).toList(),
      };
      final failed = of == null
          ? 0
          : relevant.where((c) => of.verdict(p, c) == Verdict.fail).length;
      return ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: EdgeInsets.only(left: 12 + indent, right: 12),
        selected: selected,
        selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
        title: Text(label),
        trailing: Text.rich(
          TextSpan(
            children: [
              if (failed > 0) ...[
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(Icons.close, size: 14, color: error),
                ),
                TextSpan(
                  text: '$failed   ',
                  style: TextStyle(color: error, fontWeight: FontWeight.bold),
                ),
              ],
              TextSpan(text: count ?? (of == null ? '' : '${relevant.length}')),
            ],
          ),
        ),
        onTap: onTap,
      );
    }

    final floors = {for (final g in groups) g.floor};
    Iterable<Circuit> on(String f) =>
        groups.where((g) => g.floor == f).expand((g) => g.circuits);
    String buildingOf(String f) => (Circuit()..level = f).building;
    String floorOf(String f) => (Circuit()..level = f).floor;
    // nagłówek budynku tylko przed jego pierwszym piętrem
    bool first(String f) =>
        floors.firstWhere((o) => buildingOf(o) == buildingOf(f)) == f;
    return ListView(
      children: [
        for (final t in Test.values) ...[
          node(
            t.label,
            indent: 0,
            of: t,
            points: p.circuits,
            selected: t == test && floor == null,
            onTap: () => onSelect(t, null, null),
          ),
          if (t == test)
            for (final f in floors) ...[
              if (buildingOf(f) case final b when b.isNotEmpty && first(f))
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 8, 12, 2),
                  child: Text(b, style: Theme.of(context).textTheme.labelLarge),
                ),
              if (floorOf(f).isNotEmpty || buildingOf(f).isNotEmpty)
                node(
                  floorOf(f).isEmpty ? 'Bez piętra' : floorOf(f),
                  indent: buildingOf(f).isEmpty ? 14 : 28,
                  of: t,
                  points: on(f),
                  selected: floor == f && room == null,
                  onTap: () => onSelect(t, f, null),
                ),
              for (final g in groups.where((g) => g.floor == f))
                node(
                  g.room.isEmpty ? 'Bez pomieszczenia' : g.room,
                  indent: f.isEmpty
                      ? 14
                      : buildingOf(f).isEmpty
                      ? 28
                      : 42,
                  of: t,
                  points: g.circuits,
                  selected: floor == g.floor && room == g.room,
                  onTap: () => onSelect(t, g.floor, g.room),
                ),
            ],
        ],
        const Divider(),
        node(
          'Zdjęcia i rysunki',
          indent: 0,
          count: '$pictures',
          onTap: onPictures,
        ),
        node('Dane obiektu', indent: 0, onTap: onData),
      ],
    );
  }
}
