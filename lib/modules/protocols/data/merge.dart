import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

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
  if (c.breakerProduct.isNotEmpty) 'Wyłącznik': c.breakerProduct,
  if (c.rcdProduct.isNotEmpty) 'Różnicówka': c.rcdProduct,
};

final _phaseEnd = RegExp(r' \(L([123])\)');

/// Punkty „… (L1)”, „… (L2)” to fazy jednego obwodu: ich izolacja dostaje
/// osobne pary (L1-PE, L2-PE), zamiast nadpisywać się pod „L-PE”.
List<Circuit> _byPhase(List<Circuit> points) {
  final found = [for (final c in points) _phaseEnd.firstMatch(c.name)?[1]];
  if (found.nonNulls.toSet().length < 2) return points;
  return [
    for (final (i, c) in points.indexed)
      if (found[i] case final l?)
        Circuit.fromJson({
          ...c.toJson(),
          'name': c.name.replaceFirst(_phaseEnd, ''),
          'phases': 3,
          'iso': {
            for (final e in c.iso.entries)
              e.key.startsWith('L-') ? 'L$l${e.key.substring(1)}' : e.key:
                  e.value,
          },
        })
      else
        c,
  ];
}

/// Przenosi z [from] do [to] jeden wynik wybrany przy łączeniu.
void _take(String label, Circuit from, Circuit to) {
  switch (label) {
    case 'Zabezpieczenie':
      to
        ..type = from.type
        ..amps = from.amps;
    case 'Ia':
      to.ia = from.ia;
    case 'Zs':
      to.zs = from.zs;
    case 'Z L-N':
      to.zn = from.zn;
    case 'Riso':
      to.riso = from.riso;
    case 'RCD':
      to
        ..rcdMa = from.rcdMa
        ..rcdType = from.rcdType
        ..selective = from.selective;
    case 't RCD':
      to.rcdTime = from.rcdTime;
    case 'Ia RCD':
      to.rcdTrip = from.rcdTrip;
    case 'Ud':
      to.touch = from.touch;
    case 'R PE':
      to.pe = from.pe;
    case 'Oznaczenie':
      to.symbol = from.symbol;
    case 'Wyłącznik':
      to
        ..maker = from.maker
        ..breaker = from.breaker;
    case 'Różnicówka':
      to
        ..rcdMaker = from.rcdMaker
        ..rcdModel = from.rcdModel;
    default:
      if (label.startsWith('Riso ')) {
        final pair = label.substring(5);
        to.iso[pair] = from.iso[pair]!;
      }
  }
}

/// Co przepadnie, gdy zostaje [kept], a reszta się do niego dołącza.
List<MergeConflict> mergeConflicts(Circuit kept, List<Circuit> others) {
  final values = _byPhase([kept, ...others]).map(_values).toList();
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
/// w [kept] zostaje, chyba że [choose] wskazuje dla niej inną (nazwa z
/// [MergeConflict.label]); puste miejsca wypełniają kolejne punkty.
void mergeCircuits(
  Protocol p,
  Circuit kept,
  List<Circuit> others, {
  Map<String, String> choose = const {},
}) {
  final all = _byPhase([kept, ...others]);
  final renamed = all.first;
  kept
    ..name = renamed.name
    ..phases = renamed.phases;
  kept.iso
    ..clear()
    ..addAll(renamed.iso);
  for (final c in all.skip(1)) {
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
    if (kept.rcdType.isEmpty && c.hasRcd) kept.rcdType = c.rcdType;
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
        ..rcdShared = c.rcdShared
        ..rcdFrom = c.rcdFrom;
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
  for (final MapEntry(key: label, value: wanted) in choose.entries) {
    final from = all.where((c) => _values(c)[label] == wanted).firstOrNull;
    if (from != null) _take(label, from, kept);
  }
  if (kept.zs != null) kept.noLoop = false;
  if (kept.iso.isNotEmpty || kept.riso != null) kept.isoShared = false;
  // połączone ręcznie Zs z izolacją to jeden obwód i tak ma zostać
  if (kept.symbol.isEmpty &&
      kept.zs != null &&
      (kept.iso.isNotEmpty || kept.riso != null)) {
    kept.symbol = nextSymbol(p.circuits);
  }
  final gone = {for (final c in others) c.id};
  p.circuits.removeWhere((c) => gone.contains(c.id));
  // obwody za połączonym badaniem RCD wskazują teraz na [kept]
  for (final c in p.circuits) {
    if (gone.contains(c.rcdFrom)) {
      c.rcdFrom = c.id == kept.id ? '' : kept.id;
    }
  }
  p.forms[_mergedKey] = {...mergedIds(p), ...gone}.join(',');
}

/// Punkty „… (L1)”, „(L2)”, „(L3)” z jednego miejsca, które można połączyć
/// bez wybierania między różnymi wynikami. Punkt bez fazy o tej samej nazwie
/// zostaje, więc stoi pierwszy.
List<List<Circuit>> phaseGroups(List<Circuit> all) {
  final found = <String, List<Circuit>>{};
  String key(Circuit c, String name) =>
      [c.building, c.floor, c.room, c.symbol, name].join('\u001e');
  for (final c in all) {
    if (_phaseEnd.hasMatch(c.name)) {
      found
          .putIfAbsent(key(c, c.name.replaceFirst(_phaseEnd, '')), () => [])
          .add(c);
    }
  }
  return [
    for (final MapEntry(key: k, value: phases) in found.entries)
      if ({for (final c in phases) _phaseEnd.firstMatch(c.name)![1]}
          case final letters
          when letters.length > 1 && letters.length == phases.length)
        if ([...all.where((c) => key(c, c.name) == k), ...phases]
            case final group
            when mergeConflicts(group.first, group.sublist(1)).isEmpty)
          group,
  ];
}
