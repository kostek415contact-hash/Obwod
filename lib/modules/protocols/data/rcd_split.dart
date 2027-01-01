/// RCD i pętla zwarcia to osobne pomiary. Miernik trzyma je czasem w jednej
/// komórce, więc przy imporcie (i na życzenie w starszych protokołach) RCD
/// dostaje własny punkt, a ten z pętlą zostaje „za wyłącznikiem”.
library;

import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Znak punktu z badaniem RCD wydzielonym z [id].
String rcdIdOf(String id) => '$id-rcd';

/// Punkt z samym badaniem RCD: nie ma pętli ani zabezpieczenia.
bool rcdOnly(Circuit c) => c.noLoop && c.zs == null && c.testsRcd;

/// Badanie RCD siedzi w jednym punkcie z innymi pomiarami.
bool combinedRcd(Circuit c) =>
    c.testsRcd &&
    (c.zs != null ||
        c.zn != null ||
        c.riso != null ||
        c.iso.isNotEmpty ||
        c.pe != null);

/// Zabiera z [c] badanie RCD i oddaje je jako nowy punkt.
Circuit splitRcd(Circuit c) {
  final meterNote = c.note.startsWith('RCD ');
  final r = Circuit(
    id: rcdIdOf(c.id),
    name: '${c.name} (RCD)'.trim(),
    floor: c.floor,
    building: c.building,
    room: c.room,
    network: c.network,
    board: c.board,
    // różnicówka nadrzędna, jeśli była
    rcdFrom: c.rcdFrom,
    pen: c.pen,
    phases: c.phases,
    rcdMa: c.rcdMa,
    rcdType: c.rcdType,
    rcdMaker: c.rcdMaker,
    rcdModel: c.rcdModel,
    selective: c.selective,
    rcdButton: c.rcdButton,
    rcdTime: c.rcdTime,
    rcdTrip: c.rcdTrip,
    touch: c.touch,
    note: meterNote ? c.note : '',
    noLoop: true,
    isoShared: true,
  );
  c
    ..rcdShared = true
    ..rcdFrom = r.id
    ..rcdTime = null
    ..rcdTrip = null
    ..touch = null;
  if (meterNote) c.note = '';
  return r;
}

/// Rozdziela wskazane punkty; nowy staje zaraz za starym.
void splitProtocolRcd(Protocol p, Iterable<Circuit> points) {
  for (final c in points.toList()) {
    if (!combinedRcd(c)) continue;
    p.circuits.insert(p.circuits.indexOf(c) + 1, splitRcd(c));
  }
}
