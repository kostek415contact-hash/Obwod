import 'dart:convert';

import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/fields.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';

/// Rekord poprawiony niedawno na dwóch urządzeniach w różnych polach: obie
/// zmiany zostały, więc nie ma o co pytać.
typedef Merged = ({String kind, String rid, List<Change> changes});

/// Ile z magazynu zeszło łącznie, gdy tego samego dnia zdejmowało kilka osób.
typedef Taken = ({
  String name,
  String unit,
  Map<String, int> byDevice,
  int total,
});

int _time(Change c) => Hlc.parse(c.hlc).time;

List<Merged> mergedRecords(
  List<Change> changes, {
  Duration within = const Duration(hours: 1),
}) {
  final records = <(String, String), List<Change>>{};
  for (final c in changes) {
    (records[(c.kind, c.rid)] ??= []).add(c);
  }
  final found = <Merged>[];
  for (final MapEntry(key: (kind, rid), value: list) in records.entries) {
    list.sort((a, b) => b.hlc.compareTo(a.hlc));
    final newest = list.first;
    final fields = <String>{newest.field};
    final other = <Change>[];
    for (final c in list.skip(1)) {
      if (_time(newest) - _time(c) > within.inMilliseconds) break;
      // to samo pole to albo zwykła poprawka, albo „Sprawdź”
      if (c.device != newest.device && fields.add(c.field)) {
        // nowo dodany rekord nie jest „poprawieniem”
        if (c.base.isNotEmpty && newest.base.isNotEmpty) other.add(c);
      }
    }
    if (other.isNotEmpty) {
      found.add((kind: kind, rid: rid, changes: [newest, other.first]));
    }
  }
  return found
    ..sort((a, b) => b.changes.first.hlc.compareTo(a.changes.first.hlc));
}

List<Taken> takenTogether(List<Change> changes) {
  final moves = <String, Map<String, Change>>{};
  for (final c in changes) {
    if (c.kind != 'stock') continue;
    final fields = moves[c.rid] ??= {};
    final name = '${segments(c.field).last}';
    final old = fields[name];
    if (old == null || c.hlc.compareTo(old.hlc) > 0) fields[name] = c;
  }
  Object? value(Change? c) =>
      c == null || c.value.isEmpty ? null : jsonDecode(c.value);
  final days = <(Object?, Object?), List<Map<String, Change>>>{};
  for (final m in moves.values) {
    if (value(m['kind']) != 'issue' || m['$deletedMark']?.value == 'true')
      continue;
    (days[(value(m['item_id']), value(m['day']))] ??= []).add(m);
  }
  final found = <Taken>[];
  for (final list in days.values) {
    final byDevice = <String, int>{};
    var total = 0;
    for (final m in list) {
      final qty = value(m['qty']) as int? ?? 0;
      byDevice.update(
        m['qty']?.device ?? '',
        (v) => v + qty,
        ifAbsent: () => qty,
      );
      total += qty;
    }
    if (byDevice.length < 2) continue;
    found.add((
      name: '${value(list.first['name']) ?? ''}',
      unit: '${value(list.first['unit']) ?? ''}',
      byDevice: byDevice,
      total: total,
    ));
  }
  return found;
}
