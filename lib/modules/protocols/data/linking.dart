import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

/// Sama izolacja, bez punktów, oraz punkty, które czekają na izolację.
typedef Unlinked = ({List<Circuit> isolations, List<Circuit> points});

bool _read(Circuit c) => c.iso.isNotEmpty || c.riso != null;

Unlinked unlinked(List<Circuit> all) {
  final done = <String>{};
  final isolations = <Circuit>[];
  final points = <Circuit>[];
  for (final c in all) {
    if (rcdOnly(c) || !done.add(breakerKey(all, c))) continue;
    final group = pointsOf(all, c);
    if (group.every(isoOnly)) {
      isolations.add(isolationOf(group));
    } else if (!group.any(_read)) {
      points.add(group.firstWhere((o) => !isoOnly(o)));
    }
  }
  return (isolations: isolations, points: points);
}

final _cell = RegExp(r'(\d+\s*/\s*\d+)');

/// Propozycja par: po numerze komórki miernika („Izolacja 2/1” i „Pomiar
/// 2/1”) albo po kolei. Klucz i wartość to identyfikatory.
Map<String, String> suggestLinks(Unlinked u, {required bool byNumber}) {
  if (!byNumber) {
    return {
      for (var i = 0; i < u.isolations.length && i < u.points.length; i++)
        u.isolations[i].id: u.points[i].id,
    };
  }
  final free = [...u.points];
  final out = <String, String>{};
  for (final iso in u.isolations) {
    final number = _cell.firstMatch(iso.name)?[1];
    if (number == null) continue;
    final at = free.indexWhere((p) => _cell.firstMatch(p.name)?[1] == number);
    if (at >= 0) out[iso.id] = free.removeAt(at).id;
  }
  return out;
}

/// Punkty przechodzą pod wskazaną izolację i tworzą z nią jeden obwód.
void linkIsolations(List<Circuit> all, Map<String, String> pairs) {
  for (final MapEntry(key: iso, value: point) in pairs.entries) {
    final target = all.where((c) => c.id == iso).firstOrNull;
    final moved = all.where((c) => c.id == point).firstOrNull;
    if (target == null || moved == null) continue;
    joinBreaker(all, pointsOf(all, moved), target);
  }
}
