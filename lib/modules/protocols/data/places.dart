import 'package:obwod/modules/protocols/data/protocols.dart';

/// Miejsce w obiekcie: budynek, a w nim opcjonalnie piętro i pomieszczenie.
typedef Place = ({String building, String? floor, String? room});

const _key = 'places';

/// Miejsca dodane ręcznie; dzięki nim pomieszczenie może być jeszcze puste.
List<Place> savedPlaces(Protocol p) => [
  for (final line in (p.forms[_key] ?? '').split('\n'))
    if (line.isNotEmpty)
      if (line.split('\t') case final v)
        (
          building: v[0],
          floor: v.length > 1 ? v[1] : null,
          room: v.length > 2 ? v[2] : null,
        ),
];

void _store(Protocol p, Iterable<Place> places) {
  final lines = {
    for (final x in places)
      [x.building, ?x.floor, if (x.floor != null) ?x.room].join('\t'),
  }..remove('');
  lines.isEmpty ? p.forms.remove(_key) : p.forms[_key] = lines.join('\n');
}

void savePlace(Protocol p, Place place) =>
    _store(p, [...savedPlaces(p), place]);

/// Czy [x] to [at] albo coś w środku.
bool within(Place x, Place at) =>
    x.building == at.building &&
    (at.floor == null || x.floor == at.floor) &&
    (at.room == null || x.room == at.room);

void removePlace(Protocol p, Place at) =>
    _store(p, savedPlaces(p).where((x) => !within(x, at)));

/// Wszystko z [from] (punkty i dodane miejsca) przenosi do [to]. Oba wskazują
/// ten sam poziom albo [from] trafia o poziom niżej w [to].
void movePlace(Protocol p, Place from, Place to) {
  Place moved(Place x) => (
    building: to.building,
    floor: to.floor ?? x.floor,
    room: to.room ?? x.room,
  );
  for (final c in p.circuits) {
    final at = (building: c.building, floor: c.floor, room: c.room);
    if (!within(at, from)) continue;
    final next = moved(at);
    c
      ..building = next.building
      ..floor = next.floor!
      ..room = next.room!;
  }
  _store(p, [for (final x in savedPlaces(p)) within(x, from) ? moved(x) : x]);
}
