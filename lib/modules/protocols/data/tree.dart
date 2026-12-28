import 'package:obwod/modules/protocols/data/circuit.dart';

/// Punkty jednego pomieszczenia (na jednym piętrze).
typedef CircuitGroup = ({String floor, String room, List<Circuit> circuits});

/// Nazwa miejsca, np. „Parter / Kuchnia”; pusta, gdy nic nie podano.
String placeName(String floor, String room) => [
  ...floor.split(levelSeparator),
  room,
].where((s) => s.isNotEmpty).join(' / ');

/// Drzewo: budynki, w nich piętra i pomieszczenia, wszystko w kolejności
/// pojawienia się. [CircuitGroup.floor] to [Circuit.level].
List<CircuitGroup> groupCircuits(List<Circuit> circuits) {
  final buildings = <String, Map<String, Map<String, List<Circuit>>>>{};
  for (final c in circuits) {
    buildings
        .putIfAbsent(c.building, () => {})
        .putIfAbsent(c.level, () => {})
        .putIfAbsent(c.room, () => [])
        .add(c);
  }
  return [
    for (final floors in buildings.values)
      for (final f in floors.entries)
        for (final r in f.value.entries)
          (floor: f.key, room: r.key, circuits: r.value),
  ];
}

/// Kolejny wolny numer po nazwie, np. po „Gniazdo 4” będzie 5.
int nextNumber(List<Circuit> circuits, String name) {
  var last = 0;
  for (final c in circuits) {
    if (!c.name.startsWith('$name ')) continue;
    final n = int.tryParse(c.name.substring(name.length + 1));
    if (n != null && n > last) last = n;
  }
  return last + 1;
}

/// Nazwa następnego punktu: po „Gniazdo 4” jest „Gniazdo 5”. Pusta, gdy
/// poprzednia nie kończy się numerem.
String followingName(List<Circuit> circuits, String name) {
  final m = RegExp(r'^(.*\S) \d+$').firstMatch(name);
  return m == null ? '' : '${m[1]} ${nextNumber(circuits, m[1]!)}';
}
