import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Podpis klienta: kreski w polu 1000×500 i odcisk podpisanej treści.
/// Trzymany jako tekst, więc synchronizuje się razem z protokołem.
class Signature {
  Signature(this.name, this.signedAt, this.print, this.strokes);
  final String name, print;
  final int signedAt;
  final List<List<int>> strokes;

  static Signature? decode(String text) {
    if (text.isEmpty) return null;
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      return Signature(j['n'] as String, j['d'] as int, j['h'] as String, [
        for (final s in j['s'] as List) (s as List).cast<int>().toList(),
      ]);
    } on Object {
      return null;
    }
  }

  String encode() =>
      jsonEncode({'n': name, 'd': signedAt, 'h': print, 's': strokes});

  String get date {
    final d = DateTime.fromMillisecondsSinceEpoch(signedAt);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year}';
  }

  String get svg {
    final path = StringBuffer();
    for (final s in strokes) {
      if (s.length < 2) continue;
      path.write('M${s[0]} ${s[1]}');
      // kropka też ma być widoczna
      if (s.length == 2) path.write('l1 1');
      for (var i = 2; i + 1 < s.length; i += 2) {
        path.write('L${s[i]} ${s[i + 1]}');
      }
    }
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 500">'
        '<path d="$path" fill="none" stroke="#000" stroke-width="7" '
        'stroke-linecap="round" stroke-linejoin="round"/></svg>';
  }

  /// Pomija wartości puste, żeby pola dodane w nowszych wersjach programu
  /// nie unieważniały starych podpisów.
  static String fingerprint(Object content) {
    Object? clean(Object? v) => switch (v) {
      Map() => {
        for (final e in v.entries)
          if (e.value != null && e.value != '' && e.value != false)
            e.key: clean(e.value),
      },
      List() => [for (final x in v) clean(x)],
      _ => v,
    };
    return sha256.convert(utf8.encode(jsonEncode(clean(content)))).toString();
  }
}
