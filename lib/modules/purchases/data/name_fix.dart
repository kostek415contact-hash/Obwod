/// Poprawianie słów, które skaner przekręcił na wyblakłym paragonie.
library;

import 'dart:math';

import 'package:obwod/core/util/money.dart';

/// Słowa, które często stoją na paragonach z hurtowni elektrycznej.
const _electrical =
    'adapter aparatowy automat bezpiecznik bezpieczniki biały bryzgoszczelny '
    'czarny czujnik dławik dławnica dzwonek elewacyjny gniazdo gniazdko '
    'hermetyczny instalacyjny izolacja izolacyjna kabel kanał kinkiet klips '
    'kołek kołki konektor końcówka kontaktron korytko koszulka łącznik '
    'licznik listwa męski mocowanie mostek nasuwka nadprądowy naświetlacz '
    'natynkowy oczkowa odgromowy ogranicznik opaska oprawa osłona panel '
    'peszel plafon płaska podtynkowy pojedynczy potrójny podwójny przekaźnik '
    'przełącznik przewód przycisk puszka ramka rozdzielnica rozłącznik rura '
    'ściemniacz siłowy stycznik sufitowy szary szyna taśma termokurczliwa '
    'transformator tulejka uchwyt uziemienie widełkowa wkręt włącznik wtyczka '
    'wtyk wyłącznik zaciskowa zaczep zaczepem zasilacz żeński złączka żarówka';

/// Litery, które skaner myli na wąskim druku termicznym.
const _confused = {
  'mw', 'nw', 'aw', 'hw', 'it', 'il', 'ah', 'hn', 'hm', 'mn', 'ar', //
  'co', 'ef', 'uv', 'cg',
};

final _letters = RegExp(r'^[A-Za-zĄĆĘŁŃÓŚŹŻąćęłńóśźż]{4,}$');

/// Koszt zamiany [a] w [b]: pomyłki skanera są tanie, reszta kosztuje 1.
double _distance(String a, String b) {
  var row = [for (var j = 0; j <= b.length; j++) j.toDouble()];
  for (var i = 1; i <= a.length; i++) {
    final next = [i.toDouble()];
    for (var j = 1; j <= b.length; j++) {
      final x = a[i - 1], y = b[j - 1];
      final swap = x == y
          ? 0.0
          : _confused.contains(x.compareTo(y) < 0 ? '$x$y' : '$y$x')
          ? 0.4
          : 1.0;
      next.add(min(row[j - 1] + swap, min(row[j] + 1, next[j - 1] + 1)));
    }
    row = next;
  }
  return row.last;
}

/// Jedyne najbliższe słowo ze słownika albo null. Przy remisie nie zgadujemy.
String? _closest(String word, Map<String, String> words, {bool cut = false}) {
  final limit = word.length < 6 || cut ? 0.4 : 0.8;
  var best = limit + 0.01;
  String? found;
  var tie = false;
  for (final e in words.entries) {
    var key = e.key;
    double d;
    if (cut) {
      // lewy brzeg wyblakł: słowu brakuje do trzech pierwszych liter
      final missing = key.length - word.length;
      if (missing < 1 || missing > 3) continue;
      key = key.substring(missing);
      d = _distance(word, key);
    } else {
      if ((key.length - word.length).abs() > 1) continue;
      d = _distance(word, key);
    }
    if (d < best - 0.001) {
      best = d;
      found = e.value;
      tie = false;
    } else if ((d - best).abs() <= 0.001) {
      tie = true;
    }
  }
  return tie ? null : found;
}

Map<String, String> _dictionary(Iterable<String> names) => {
  for (final name in names)
    for (final w in name.split(RegExp(r'\s+')))
      if (_letters.hasMatch(w)) fold(w): w,
};

/// Nazwa z poprawionymi słowami. [known] to nazwy z cennika. Słów z cyframi
/// (wymiary, prądy, symbole) nigdy nie ruszamy.
String fixName(String name, Iterable<String> known) {
  final builtIn = _dictionary([_electrical]);
  final own = _dictionary(known);
  final words = name.split(' ');
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    if (!_letters.hasMatch(word)) continue;
    final key = fold(word);
    if (builtIn.containsKey(key)) continue;
    var fixed = _closest(key, builtIn);
    if (fixed == null && !own.containsKey(key)) {
      fixed = _closest(key, own);
      if (fixed == null && i == 0 && key.length >= 5) {
        fixed = _closest(key, {...own, ...builtIn}, cut: true);
      }
    }
    if (fixed == null) continue;
    words[i] = word == word.toUpperCase() ? fixed.toUpperCase() : fixed;
  }
  return words.join(' ');
}
