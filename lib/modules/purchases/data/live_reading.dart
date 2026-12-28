/// Łączy odczyty z kolejnych klatek kamery w jeden paragon. Każda klatka
/// widzi tylko kawałek dokumentu i czasem coś przekręci, więc pozycje są
/// dopasowywane po kolejności, a o treści decyduje większość odczytów.
library;

import 'dart:math';

import 'package:obwod/modules/purchases/data/receipt_parser.dart';

/// Jedna pozycja dokumentu ze wszystkimi jej odczytami.
class LiveLine {
  LiveLine(DocLine first) : readings = [first];
  final List<DocLine> readings;

  int get seen => readings.length;

  static String _numbers(DocLine l) =>
      '${l.qty} ${l.price} ${l.total} ${l.discount}';

  /// Najczęstszy odczyt liczb, a przy remisie ten, w którym się zgadzają;
  /// nazwa i jednostka też większością głosów.
  DocLine get best {
    final votes = <String, int>{};
    for (final r in readings) {
      final full = r.total != null && r.consistent;
      votes.update(
        _numbers(r),
        (v) => v + (full ? 3 : 2),
        ifAbsent: () => full ? 3 : 2,
      );
    }
    final winner = votes.entries.reduce((a, b) => b.value > a.value ? b : a);
    final numbers = readings.firstWhere((r) => _numbers(r) == winner.key);
    return DocLine(
      name: _words(readings.map((r) => r.name)),
      unit: _common(readings.map((r) => r.unit)),
      qty: numbers.qty,
      price: numbers.price,
      total: numbers.total,
      discount: numbers.discount,
    );
  }

  /// Te same liczby trzy razy i ilość razy cena daje wartość.
  bool get sure {
    final b = best;
    return b.total != null &&
        b.consistent &&
        readings.where((r) => _numbers(r) == _numbers(b)).length >= 3;
  }
}

/// Najczęstsza wartość, przy remisie dłuższa (mniej obcięta).
String _common(Iterable<String> values) {
  final count = <String, int>{};
  for (final v in values) {
    count.update(v, (n) => n + 1, ifAbsent: () => 1);
  }
  return count.entries.reduce((a, b) {
    if (a.value != b.value) return b.value > a.value ? b : a;
    return b.key.length > a.key.length ? b : a;
  }).key;
}

/// Nazwa złożona słowo po słowie: każdy odczyt psuje zwykle inne litery.
/// Liczą się odczyty z najczęstszą liczbą słów.
String _words(Iterable<String> names) {
  final split = [for (final n in names) n.split(' ')];
  final length = int.parse(_common(split.map((w) => '${w.length}')));
  return [
    for (var i = 0; i < length; i++)
      _common([
        for (final w in split)
          if (w.length == length) w[i],
      ]),
  ].join(' ');
}

/// Podobieństwo nazw od 0 do 1 (wspólne pary liter).
double _alike(String a, String b) {
  Set<String> pairs(String s) {
    final t = s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    return {for (var i = 0; i + 1 < t.length; i++) t.substring(i, i + 2)};
  }

  final x = pairs(a), y = pairs(b);
  if (x.isEmpty || y.isEmpty) return a == b ? 1 : 0;
  return 2 * x.intersection(y).length / (x.length + y.length);
}

/// Jak pewne jest, że to ta sama pozycja; 0 oznacza inną.
double _match(DocLine a, DocLine b) {
  final name = _alike(a.name, b.name);
  final qty = a.qty == b.qty, price = a.price == b.price;
  if (qty && price && name >= 0.3) return 2 + name;
  if ((qty || price) && name >= 0.6) return 1 + name;
  if (name >= 0.85) return name;
  return 0;
}

class LiveReading {
  final _lines = <LiveLine>[];
  final _totals = <int, int>{};

  /// Pozycje widziane co najmniej dwa razy; pojedynczy odczyt to zwykle
  /// pomyłka skanera.
  List<LiveLine> get lines => [
    for (final l in _lines)
      if (l.seen > 1) l,
  ];

  int? get total => _totals.isEmpty
      ? null
      : _totals.entries.reduce((a, b) => b.value > a.value ? b : a).key;

  Receipt get receipt => Receipt([for (final l in lines) l.best], total);

  /// Suma pozycji zgadza się z sumą dokumentu, czyli mamy całość.
  bool get complete {
    final t = total;
    return t != null && lines.isNotEmpty && receipt.sum == t;
  }

  void add(Receipt frame) {
    final t = frame.total;
    if (t != null) _totals.update(t, (n) => n + 1, ifAbsent: () => 1);
    if (frame.lines.isEmpty) return;

    // dopasowanie dwóch ciągów z zachowaniem kolejności, więc dwie takie same
    // pozycje na paragonie zostają dwiema pozycjami
    final old = [for (final l in _lines) l.best];
    final n = old.length, m = frame.lines.length;
    final score = List.generate(n + 1, (_) => List.filled(m + 1, 0.0));
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        final same = _match(old[i], frame.lines[j]);
        score[i][j] = [
          score[i + 1][j],
          score[i][j + 1],
          if (same > 0) same + score[i + 1][j + 1],
        ].reduce(max);
      }
    }

    final merged = <LiveLine>[];
    final fresh = <LiveLine>[];
    var i = 0, j = 0;
    while (i < n && j < m) {
      final same = _match(old[i], frame.lines[j]);
      if (same > 0 && score[i][j] == same + score[i + 1][j + 1]) {
        // nowe pozycje sprzed dopasowanej wchodzą tuż przed nią
        merged.addAll(fresh);
        fresh.clear();
        merged.add(_lines[i++]..readings.add(frame.lines[j++]));
      } else if (score[i][j] == score[i + 1][j]) {
        merged.add(_lines[i++]);
      } else {
        fresh.add(LiveLine(frame.lines[j++]));
      }
    }
    fresh.addAll(frame.lines.skip(j).map(LiveLine.new));
    merged
      ..addAll(fresh)
      ..addAll(_lines.skip(i));
    _lines
      ..clear()
      ..addAll(merged);
  }
}
