import 'dart:convert';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/fields.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';

/// Pole do sprawdzenia: dwie różne wartości, o których autorzy nawzajem nie
/// wiedzieli. [value] obowiązuje, [others] czekają na decyzję.
class Collision {
  const Collision(this.kind, this.rid, this.field, this.value, this.others);
  final String kind, rid, field, value;
  final List<Change> others;
}

/// Zbiór wszystkich znanych zmian. Wynik zależy tylko od tego, jakie zmiany w
/// nim są, a nie od kolejności ani liczby ich nadejścia.
class ChangeLog {
  ChangeLog(this.clock, {this.author = ''});

  final HlcClock clock;
  final String author;

  final _all = <String, Change>{};
  // (rodzaj, id) -> pole -> zmiany
  final _records = <(String, String), Map<String, List<Change>>>{};

  Iterable<Change> get changes => _all.values;
  Iterable<(String, String)> get records => _records.keys;

  /// Dopisuje zmiany; powtórzone pomija. Zwraca liczbę nowych.
  int add(Iterable<Change> incoming) {
    var added = 0;
    for (final c in incoming) {
      if (_all.containsKey(c.cid)) continue;
      _all[c.cid] = c;
      clock.see(c.hlc);
      ((_records[(c.kind, c.rid)] ??= {})[c.field] ??= []).add(c);
      added++;
    }
    return added;
  }

  static int _newer(Change a, Change b) {
    final by = a.hlc.compareTo(b.hlc);
    return by != 0 ? by : a.cid.compareTo(b.cid);
  }

  static Change _winner(List<Change> list) =>
      list.reduce((a, b) => _newer(a, b) >= 0 ? a : b);

  /// Zmiany, których żadna inna nie zastąpiła; obowiązująca na początku.
  static List<Change> _heads(List<Change> list) {
    final seen = {for (final c in list) ...c.seen};
    return [
      for (final c in list)
        if (!seen.contains(c.hlc)) c,
    ]..sort((a, b) => _newer(b, a));
  }

  Map<String, String> _current(Map<String, List<Change>> fields) => {
    for (final e in fields.entries) e.key: _winner(e.value).value,
  };

  /// Treść zamrożona przy zatwierdzeniu albo null, gdy protokół nie jest
  /// zatwierdzony.
  Map<String, String>? _frozen(Map<String, String> current) {
    final stored = current[path([approvedMark])] ?? '';
    if (stored.isEmpty ||
        current[path(['data', 'protocolState'])] != '"approved"') {
      return null;
    }
    return (jsonDecode(jsonDecode(stored) as String) as Map).cast();
  }

  Map<String, String> _visible(Map<String, List<Change>> fields) {
    final current = _current(fields);
    final frozen = _frozen(current);
    if (frozen == null) return current;
    // o usunięciu i stanie zatwierdzenia decydują bieżące zmiany
    return {
      ...frozen,
      for (final key in [
        path([deletedMark]),
        path([approvedMark]),
        path(['data', 'protocolState']),
      ])
        if (current.containsKey(key)) key: current[key]!,
    };
  }

  /// Rekord złożony ze zmian albo null, gdy nic o nim nie wiadomo.
  Doc? doc(String kind, String rid) {
    final fields = _records[(kind, rid)];
    if (fields == null) return null;
    final visible = _visible(fields);
    return Doc(
      assemble(kind, visible),
      deleted: visible[path([deletedMark])] == 'true',
    );
  }

  /// Zapisuje jako zmiany to, czym [next] różni się od obecnego stanu. Zmiana
  /// pola oznaczonego „sprawdź” jest zarazem decyzją o nim.
  List<Change> record(String kind, String rid, Doc next) {
    final fields = _records[(kind, rid)] ?? const <String, List<Change>>{};
    final old = _visible(fields);
    final made = <Change>[];

    void put(String field, String value, [Iterable<List<Change>>? covering]) {
      final base = <String>{
        for (final list in [?fields[field], ...?covering])
          for (final head in _heads(list)) head.hlc,
      };
      made.add(
        Change(
          cid: newId(),
          kind: kind,
          rid: rid,
          field: field,
          value: value,
          hlc: '${clock.next()}',
          base: base.join(' '),
          device: clock.device,
          author: author,
        ),
      );
    }

    // usunięcie pamięta wszystko, co widziało pod usuwanym miejscem
    Iterable<List<Change>> under(List<Object?> at) sync* {
      for (final e in fields.entries) {
        final s = segments(e.key);
        if (s.length > at.length &&
            path(s.sublist(0, at.length).cast()) == path(at.cast())) {
          yield e.value;
        }
      }
    }

    final record = path([deletedMark]);
    if (next.deleted) {
      if (old[record] != 'true') put(record, 'true', fields.values);
    } else {
      final flat = flatten(kind, next.data);
      if (old[record] != 'false') put(record, 'false');
      for (final e in flat.lists.entries) {
        final list = segments(e.key);
        String at(String id) => path([
          ...list.cast(),
          [id],
          orderMark,
        ]);
        final places = {
          for (final id in e.value)
            if ((old[at(id)] ?? '').isNotEmpty)
              id: (jsonDecode(old[at(id)]!) as num).toDouble(),
        };
        for (final p in placeItems(e.value, places).entries) {
          put(at(p.key), jsonEncode(p.value));
        }
      }
      for (final e in flat.values.entries) {
        if (old[e.key] != e.value) put(e.key, e.value);
      }
      // pozycje, których już nie ma, także gdy znikła cała lista
      for (final field in old.keys) {
        final s = segments(field);
        if (s.length > 2 &&
            s.last == deletedMark &&
            s[s.length - 2] is List &&
            old[field] == 'false' &&
            !flat.values.containsKey(field)) {
          put(field, 'true', under(s.sublist(0, s.length - 1)));
        }
      }
      // pola, których nowa treść już nie ma (poza usuniętymi pozycjami)
      for (final field in old.keys) {
        final s = segments(field);
        if (s.last is int && s.last != mapMark && s.last != listMark) continue;
        if (old[field]!.isEmpty || flat.values.containsKey(field)) continue;
        final item = s.lastIndexWhere((x) => x is List);
        if (item >= 0 &&
            !flat.values.containsKey(
              path([...s.sublist(0, item + 1).cast(), deletedMark]),
            )) {
          continue;
        }
        put(field, '');
      }
    }
    add(made);
    if (kind == 'protocol' &&
        made.isNotEmpty &&
        !next.deleted &&
        _current(_records[(kind, rid)]!)[path(['data', 'protocolState'])] ==
            '"approved"') {
      // to widział autor: poprzedni widok i jego własne zmiany, razem z
      // kolejnością pozycji; cudze, których nie widział, zostają poza treścią
      final snapshot = {...old, for (final c in made) c.field: c.value}
        ..remove(path([approvedMark]));
      put(path([approvedMark]), jsonEncode(jsonEncode(snapshot)));
      add([made.last]);
    }
    return made;
  }

  /// Czy zmiana usunięcia nie widziała czegoś, co pod nią wpisano.
  List<Change> _unseen(Change removal, Map<String, List<Change>> fields) {
    final s = segments(removal.field);
    final at = path(s.sublist(0, s.length - 1).cast());
    final seen = {
      for (final c in fields[removal.field]!)
        if (c.value == removal.value) ...c.seen,
    };
    return [
      for (final e in fields.entries)
        if (e.key != removal.field &&
            segments(e.key).length >= s.length &&
            segments(e.key).last is String &&
            path(segments(e.key).sublist(0, s.length - 1).cast()) == at)
          for (final head in _heads(e.value))
            if (!seen.contains(head.hlc) &&
                head.value.isNotEmpty &&
                head.device != removal.device)
              head,
    ];
  }

  /// Pola do sprawdzenia: w rekordach [only] albo we wszystkich.
  List<Collision> collisions([Iterable<(String, String)>? only]) {
    final result = <Collision>[];
    for (final key in only ?? _records.keys) {
      final (kind, rid) = key;
      final fields = _records[key] ?? const <String, List<Change>>{};
      final current = _current(fields);
      final frozen = _frozen(current);
      for (final f in fields.entries) {
        final s = segments(f.key);
        // kolejność i znaczniki budowy rekordu nie są do rozstrzygania
        if (s.last is int && s.last != deletedMark) continue;
        final heads = _heads(f.value);
        if (heads.isEmpty) continue;
        final winner = heads.first;
        var others = [
          for (final c in heads.skip(1))
            if (c.value != winner.value) c,
        ];
        if (s.last == deletedMark && winner.value == 'true') {
          others = [...others, ..._unseen(winner, fields)];
        }
        // zmiana zatwierdzonego protokołu nie wchodzi, ale jej nie gubimy
        if (frozen != null &&
            winner.value != (frozen[f.key] ?? '') &&
            s.first == 'data' &&
            s.last != 'protocolState' &&
            !(s.length > 1 &&
                (s[1] == 'stateBy' ||
                    s[1] == 'stateAt' ||
                    s[1] == 'stateNote'))) {
          others = [winner, ...others];
        }
        if (others.isNotEmpty) {
          final value = frozen != null && s.first == 'data'
              ? frozen[f.key] ?? ''
              : winner.value;
          result.add(Collision(kind, rid, f.key, value, others));
        }
      }
    }
    return result..sort(
      (a, b) => '${a.kind}${a.rid}${a.field}'.compareTo(
        '${b.kind}${b.rid}${b.field}',
      ),
    );
  }

  /// Rozstrzygnięcie: [value] staje się obowiązującą wartością, a wszystko,
  /// co było do sprawdzenia, uznaje się za widziane.
  Change resolve(Collision c, String value) {
    final fields = _records[(c.kind, c.rid)]!;
    final base = <String>{
      for (final head in _heads(fields[c.field]!)) head.hlc,
      for (final other in c.others) other.hlc,
    };
    final change = Change(
      cid: newId(),
      kind: c.kind,
      rid: c.rid,
      field: c.field,
      value: value,
      hlc: '${clock.next()}',
      base: base.join(' '),
      device: clock.device,
      author: author,
    );
    add([change]);
    return change;
  }
}
