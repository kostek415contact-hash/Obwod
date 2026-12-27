import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

/// Słowa nazwy bez polskich znaków; 3x2,5 i 3X2.5 to to samo.
List<String> _words(String name) =>
    fold(name)
        .replaceAll(',', '.')
        .replaceAll('×', 'x')
        .split(RegExp(r'[^a-z0-9./]+'))
        .map((w) => w.replaceAll(RegExp(r'^[./]+|[./]+$'), ''))
        .where((w) => w.length > 1)
        .toList();

bool _number(String w) => RegExp(r'\d').hasMatch(w);

/// 0..1. Skróty z paragonu ("przew") pasują do początku słowa, a różne
/// wymiary i prądy (3x1.5 i 3x2.5, B16 i B10) mocno obniżają wynik.
double similarity(String document, String item) {
  final a = _words(document), b = _words(item);
  if (a.isEmpty || b.isEmpty) return 0;
  bool same(String x, String y) =>
      x == y ||
      !_number(x) &&
          !_number(y) &&
          x.length > 2 &&
          y.length > 2 &&
          (x.startsWith(y) || y.startsWith(x));
  final hitA = a.where((x) => b.any((y) => same(x, y))).length;
  final hitB = b.where((y) => a.any((x) => same(x, y))).length;
  var score = (hitA / a.length + hitB / b.length) / 2;
  final numbersB = b.where(_number).toSet();
  final numbersA = a.where(_number).toSet();
  if (numbersB.isNotEmpty &&
      numbersA.isNotEmpty &&
      !numbersA.containsAll(numbersB)) {
    score *= 0.35;
  }
  return score;
}

/// Najbardziej podobne materiały, od najlepszego.
List<PriceItem> similarItems(
  Iterable<PriceItem> items,
  String name, {
  int limit = 3,
}) {
  final scored = [
    for (final i in items)
      if (i.kind == ItemKind.material) (i, similarity(name, i.name)),
  ]..removeWhere((e) => e.$2 < 0.2);
  scored.sort((x, y) => y.$2.compareTo(x.$2));
  return [for (final e in scored.take(limit)) e.$1];
}
