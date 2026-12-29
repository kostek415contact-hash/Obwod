import 'dart:convert';

import 'package:obwod/modules/sync/data/documents.dart';

/// Obie strony zmieniły to samo na różne sposoby.
class _Clash implements Exception {}

const _absent = Object();

bool _equal(Object? a, Object? b) {
  if (identical(a, _absent) || identical(b, _absent)) return identical(a, b);
  return Doc({'v': a}).canonical == Doc({'v': b}).canonical;
}

Object? _merge(Object? base, Object? local, Object? remote) {
  if (_equal(local, remote)) return local;
  if (_equal(local, base)) return remote;
  if (_equal(remote, base)) return local;
  // mapy dodanej po obu stronach (np. „forms”) nie ma w bazie: łączymy od zera
  if (identical(base, _absent) && local is Map && remote is Map) {
    base = <String, dynamic>{};
  }
  if (base is Map && local is Map && remote is Map) {
    final result = <String, dynamic>{};
    for (final k in <String>{...remote.keys.cast(), ...local.keys.cast()}) {
      Object? at(Map<Object?, Object?> m) => m.containsKey(k) ? m[k] : _absent;
      // zdjęć w starszych dokumentach nie ma wcale
      List<Object?> of(Map<Object?, Object?> m) =>
          (k == 'pictures' || k == 'attachments' ? m[k] ?? const [] : m[k])
              as List;
      final v =
          const {
            'lines',
            'circuits',
            'devices',
            'pictures',
            'attachments',
          }.contains(k)
          ? _list(of(base), of(local), of(remote))
          : _merge(at(base), at(local), at(remote));
      if (!identical(v, _absent)) result[k] = v;
    }
    return result;
  }
  throw _Clash();
}

/// Listy pozycji i obwodów: łączone po identyfikatorach.
List<Object?> _list(List base, List local, List remote) {
  Map<String, Object?> byId(List list) => {
    for (var i = 0; i < list.length; i++)
      (list[i] as Map)['id'] as String? ?? 'i$i': {
        ...list[i] as Map<String, dynamic>,
        'id': (list[i] as Map)['id'] ?? 'i$i',
      },
  };
  final b = byId(base), l = byId(local), r = byId(remote);
  final result = <Object?>[];
  // kolejność z serwera, a nowe lokalne na końcu
  for (final id in <String>{...r.keys, ...l.keys}) {
    Object? at(Map<String, Object?> m) => m.containsKey(id) ? m[id] : _absent;
    final v = _merge(at(b), at(l), at(r));
    if (!identical(v, _absent)) result.add(v);
  }
  return result;
}

/// Łączy wycenę, protokół albo rozdzielnicę zmienione na dwóch urządzeniach: różne pozycje,
/// obwody i pola przechodzą obie. Zwraca null, gdy się nie da.
Doc? mergeDocs(String kind, Doc base, Doc local, Doc remote) {
  if (!const {'quote', 'protocol', 'board'}.contains(kind)) return null;
  // protokół i rozdzielnica trzymają treść jako zapis JSON
  final packed = kind != 'quote';
  if (base.deleted || local.deleted || remote.deleted) return null;
  try {
    Map<String, dynamic> open(Doc d) => packed
        ? {...d.data, 'data': jsonDecode(d.data['data'] as String)}
        : d.data;
    // w zatwierdzony protokół nic się już samo nie dopisuje
    if (kind == 'protocol' &&
        (remote.data['data'] as String).contains(
          '"protocolState":"approved"',
        )) {
      return null;
    }
    final merged =
        _merge(open(base), open(local), open(remote)) as Map<String, dynamic>;
    if (packed) merged['data'] = jsonEncode(merged['data']);
    return Doc(merged);
  } on _Clash {
    return null;
  } on TypeError {
    return null; // nieoczekiwany kształt: zostaje zwykłe odłożenie
  } on FormatException {
    return null;
  }
}
