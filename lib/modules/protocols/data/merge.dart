import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Łączenie punktów, które są jednym: pętla i izolacja z osobnych komórek
/// miernika albo badanie RCD rozrzucone po dwóch bankach.

/// Wynik, który przy łączeniu ma w dwóch punktach dwie różne wartości.
typedef MergeConflict = ({String label, String kept, List<String> dropped});

/// Znaki punktów wchłoniętych przez inne: kolejny import ich nie przywraca.
const _mergedKey = 'merged';

Set<String> mergedIds(Protocol p) => {
  ...(p.forms[_mergedKey] ?? '').split(',').where((s) => s.isNotEmpty),
};

/// Wszystko, co z punktu da się przenieść i co może być sprzeczne.
Map<String, String> _values(Circuit c) => {
  if (c.amps != null) 'Zabezpieczenie': '${c.type}${formatNumber(c.amps)}',
  if (c.ia != null) 'Ia': formatNumber(c.ia),
  if (c.zs != null) 'Zs': formatNumber(c.zs),
  if (c.zn != null) 'Z L-N': formatNumber(c.zn),
  if (c.riso != null) 'Riso': formatNumber(c.riso),
  for (final e in c.iso.entries) 'Riso ${e.key}': e.value,
  if (c.hasRcd)
    'RCD': '${c.rcdMa} mA ${c.rcdType}${c.selective ? ' S' : ''}'.trim(),
  if (c.rcdTime != null) 't RCD': formatNumber(c.rcdTime),
  if (c.rcdTrip != null) 'Ia RCD': formatNumber(c.rcdTrip),
  if (c.touch != null) 'Ud': formatNumber(c.touch),
  if (c.pe != null) 'R PE': formatNumber(c.pe),
  if (c.symbol.isNotEmpty) 'Oznaczenie': c.symbol,
};

/// Co przepadnie, gdy zostaje [kept], a reszta się do niego dołącza.
List<MergeConflict> mergeConflicts(Circuit kept, List<Circuit> others) {
  final values = [kept, ...others].map(_values).toList();
  return [
    for (final label in {for (final v in values) ...v.keys})
      if ([for (final v in values) ?v[label]] case final all
          when all.toSet().length > 1)
        (
          label: label,
          kept: all.first,
          dropped: all.toSet().where((v) => v != all.first).toList(),
        ),
  ];
}

/// Dołącza [others] do [kept] i usuwa je z protokołu. Wartość już wpisana
/// w [kept] zostaje; puste miejsca wypełniają kolejne punkty.
void mergeCircuits(Protocol p, Circuit kept, List<Circuit> others) {
  for (final c in others) {
    if (kept.name.isEmpty) kept.name = c.name;
    if (kept.symbol.isEmpty) kept.symbol = c.symbol;
    if (kept.room.isEmpty && kept.floor.isEmpty && kept.building.isEmpty) {
      kept
        ..room = c.room
        ..floor = c.floor
        ..building = c.building;
    }
    if (kept.breaker.isEmpty && kept.maker.isEmpty) {
      kept
        ..breaker = c.breaker
        ..maker = c.maker;
    }
    if (kept.rcdModel.isEmpty && kept.rcdMaker.isEmpty) {
      kept
        ..rcdModel = c.rcdModel
        ..rcdMaker = c.rcdMaker;
    }
    if (kept.network.isEmpty) kept.network = c.network;
    if (kept.amps == null && c.amps != null) {
      kept
        ..type = c.type
        ..amps = c.amps;
    }
    kept
      ..ia ??= c.ia
      ..zs ??= c.zs
      ..zn ??= c.zn
      ..riso ??= c.riso
      ..rcdTime ??= c.rcdTime
      ..rcdTrip ??= c.rcdTrip
      ..touch ??= c.touch
      ..pe ??= c.pe;
    // napięcie probiercze idzie razem z odczytem izolacji
    if (kept.iso.isEmpty && c.iso.isNotEmpty) kept.testVoltage = c.testVoltage;
    for (final e in c.iso.entries) {
      kept.iso.putIfAbsent(e.key, () => e.value);
    }
    if (!kept.hasRcd && c.hasRcd) {
      kept
        ..rcdMa = c.rcdMa
        ..rcdType = c.rcdType
        ..selective = c.selective
        ..rcdButton = c.rcdButton
        ..rcdShared = c.rcdShared;
    } else if (c.testsRcd) {
      kept.rcdShared = false;
    }
    if (c.phases > kept.phases) kept.phases = c.phases;
    kept
      ..pen = kept.pen || c.pen
      ..selv = kept.selv || c.selv
      ..noLoop = kept.noLoop && c.noLoop
      ..isoShared = kept.isoShared && c.isoShared;
    if (c.note.isNotEmpty && !kept.note.contains(c.note)) {
      kept.note = kept.note.isEmpty ? c.note : '${kept.note}; ${c.note}';
    }
  }
  if (kept.zs != null) kept.noLoop = false;
  if (kept.iso.isNotEmpty || kept.riso != null) kept.isoShared = false;
  final gone = {for (final c in others) c.id};
  p.circuits.removeWhere((c) => gone.contains(c.id));
  p.forms[_mergedKey] = {...mergedIds(p), ...gone}.join(',');
}
