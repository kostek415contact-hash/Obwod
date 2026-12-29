import 'dart:convert';

/// Rozkłada rekord na osobne pola i składa go z powrotem.
///
/// Adres pola to lista JSON: nazwy kluczy, a dla pozycji listy `["id"]`.
/// Liczba na końcu to znacznik zamiast wartości.
const deletedMark = 0; // rekord lub pozycja usunięta
const orderMark = 1; // miejsce pozycji na liście
const approvedMark = 2; // treść protokołu w chwili zatwierdzenia
const mapMark = 3; // w tym miejscu jest mapa, nawet pusta
const listMark = 4; // w tym miejscu jest lista pozycji, nawet pusta

/// Listy, których pozycje łączy się osobno.
const _lists = {'lines', 'circuits', 'devices', 'pictures', 'attachments'};

/// Rodzaje, których treść leży w polu „data” jako zapis JSON.
const _packed = {'protocol', 'board'};

String path(List<Object> segments) => jsonEncode(segments);
List<Object?> segments(String field) => jsonDecode(field) as List<Object?>;

Map<String, dynamic> _open(String kind, Map<String, dynamic> data) =>
    _packed.contains(kind)
    ? {...data, 'data': jsonDecode(data['data'] as String)}
    : data;

/// Pola rekordu i kolejność pozycji w jego listach.
({Map<String, String> values, Map<String, List<String>> lists}) flatten(
  String kind,
  Map<String, dynamic> data,
) {
  final values = <String, String>{};
  final lists = <String, List<String>>{};

  void walk(List<Object> at, Object? v) {
    if (v is Map) {
      if (at.isNotEmpty) values[path([...at, mapMark])] = 'true';
      for (final e in v.entries) {
        final key = e.key as String;
        final value = e.value;
        if (value is List && _lists.contains(key)) {
          final list = [...at, key];
          values[path([...list, listMark])] = 'true';
          final ids = lists[path(list)] = <String>[];
          for (var i = 0; i < value.length; i++) {
            final item = value[i];
            // pozycje bez id (stare zapisy) rozpoznajemy po miejscu
            final id = item is Map ? item['id'] as String? ?? 'i$i' : 'v:$item';
            ids.add(id);
            values[path([
                  ...list,
                  [id],
                  deletedMark,
                ])] =
                'false';
            if (item is Map) {
              walk(
                [
                  ...list,
                  [id],
                ],
                {...item, 'id': id},
              );
            }
          }
        } else {
          walk([...at, key], value);
        }
      }
    } else {
      values[path(at)] = jsonEncode(v);
    }
  }

  walk([], _open(kind, data));
  // sama obecność pozycji nie wymaga osobnych znaczników mapy
  values.removeWhere((field, _) {
    final s = segments(field);
    return s.length > 1 && s.last == mapMark && s[s.length - 2] is List;
  });
  return (values: values, lists: lists);
}

/// Składa rekord z pól. Pola usunięte mają pustą wartość i są pomijane.
Map<String, dynamic> assemble(String kind, Map<String, String> values) {
  final root = <String, dynamic>{};
  // lista -> id -> pozycja
  final items = <String, Map<String, Object?>>{};
  final order = <String, Map<String, double>>{};
  final holders = <String, (Map<String, dynamic>, String)>{};
  final gone = <String>{};
  final fields = values.keys.toList()..sort();

  for (final field in fields) {
    final s = segments(field);
    if (s.length > 2 && s.last == deletedMark && s[s.length - 2] is List) {
      if (values[field] == 'true') {
        gone.add(path(s.sublist(0, s.length - 1).cast()));
      }
    }
  }

  Map<String, dynamic>? container(List<Object?> at) {
    var map = root;
    for (var i = 0; i < at.length; i++) {
      final key = at[i] as String;
      if (i + 1 < at.length && at[i + 1] is List) {
        final list = path(at.sublist(0, i + 1).cast());
        final id = (at[i + 1] as List).single as String;
        final item = path(at.sublist(0, i + 2).cast());
        holders[list] = (map, key);
        final all = items[list] ??= {};
        if (gone.contains(item)) return null;
        if (i + 2 == at.length) {
          return all.putIfAbsent(id, () => <String, dynamic>{})
              as Map<String, dynamic>;
        }
        map = all.putIfAbsent(
          id,
          () => <String, dynamic>{},
        ) as Map<String, dynamic>;
        i++;
      } else {
        map = map.putIfAbsent(
          key,
          () => <String, dynamic>{},
        ) as Map<String, dynamic>;
      }
    }
    return map;
  }

  for (final field in fields) {
    final value = values[field]!;
    if (value.isEmpty) continue;
    final s = segments(field);
    final last = s.last;
    if (last == mapMark) {
      container(s.sublist(0, s.length - 1));
    } else if (last == listMark) {
      final at = s.sublist(0, s.length - 2);
      final map = container(at);
      if (map != null) {
        final list = path(s.sublist(0, s.length - 1).cast());
        holders[list] = (map, s[s.length - 2] as String);
        items[list] ??= {};
      }
    } else if (last == orderMark) {
      final list = path(s.sublist(0, s.length - 2).cast());
      (order[list] ??= {})[(s[s.length - 2] as List).single as String] =
          (jsonDecode(value) as num).toDouble();
    } else if (last == deletedMark) {
      if (s.length < 2 || s[s.length - 2] is! List) continue; // cały rekord
      // pozycja będąca samym napisem (zdjęcie, załącznik)
      final item = s.sublist(0, s.length - 1);
      final id = (item.last as List).single as String;
      if (value == 'false' && id.startsWith('v:')) {
        final at = item.sublist(0, item.length - 2);
        final map = container(at);
        if (map != null) {
          final list = path(item.sublist(0, item.length - 1).cast());
          holders[list] = (map, item[item.length - 2] as String);
          (items[list] ??= {})[id] = id.substring(2);
        }
      }
    } else if (last is String) {
      final map = container(s.sublist(0, s.length - 1));
      if (map != null) map[last] = jsonDecode(value);
    }
  }

  // od najgłębszych, żeby lista wewnętrzna trafiła do pozycji przed zewnętrzną
  final lists = holders.keys.toList()
    ..sort((a, b) => segments(b).length.compareTo(segments(a).length));
  for (final list in lists) {
    final (map, key) = holders[list]!;
    final all = items[list] ?? const <String, Object?>{};
    final at = order[list] ?? const <String, double>{};
    final ids = all.keys.toList()
      ..sort((a, b) {
        final by = (at[a] ?? double.maxFinite).compareTo(
          at[b] ?? double.maxFinite,
        );
        return by != 0 ? by : a.compareTo(b);
      });
    map[key] = [for (final id in ids) all[id]];
  }

  // klucze po kolei: ten sam zbiór zmian daje ten sam zapis co do znaku
  Object? sorted(Object? v) => switch (v) {
    Map() => <String, dynamic>{
      for (final k in v.keys.cast<String>().toList()..sort()) k: sorted(v[k]),
    },
    List() => v.map(sorted).toList(),
    _ => v,
  };
  final result = sorted(root) as Map<String, dynamic>;
  if (_packed.contains(kind) && result.containsKey('data')) {
    result['data'] = jsonEncode(result['data']);
  }
  return result;
}

/// Miejsca pozycji dla nowej kolejności. Pozycje, które mogą zostać przy
/// starym numerze, nie dostają zmiany.
Map<String, double> placeItems(List<String> ids, Map<String, double> old) {
  // najdłuższy rosnący ciąg starych numerów zostaje
  final tails = <int>[];
  final previous = List<int>.filled(ids.length, -1);
  for (var i = 0; i < ids.length; i++) {
    final v = old[ids[i]];
    if (v == null) continue;
    var lo = 0, hi = tails.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      old[ids[tails[mid]]]! < v ? lo = mid + 1 : hi = mid;
    }
    if (lo > 0) previous[i] = tails[lo - 1];
    lo == tails.length ? tails.add(i) : tails[lo] = i;
  }
  final keep = <int>{};
  for (var i = tails.isEmpty ? -1 : tails.last; i >= 0; i = previous[i]) {
    keep.add(i);
  }
  final result = <String, double>{};
  double? before;
  for (var i = 0; i < ids.length; i++) {
    if (keep.contains(i)) {
      before = old[ids[i]];
      continue;
    }
    var next = i + 1;
    while (next < ids.length && !keep.contains(next)) {
      next++;
    }
    final after = next < ids.length ? old[ids[next]] : null;
    final double place = switch ((before, after)) {
      (null, null) => 1,
      (null, final a?) => a - 1,
      (final b?, null) => b + 1,
      (final b?, final a?) => b + (a - b) / (next - i + 1),
    };
    result[ids[i]] = before = place;
  }
  return result;
}
