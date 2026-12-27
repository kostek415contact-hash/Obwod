import 'package:obwod/core/util/money.dart';

/// Cena sprzedaży z ceny zakupu i narzutu w procentach (grosze).
int sellPrice(int buy, double markup) => (buy * (1 + markup / 100)).round();

double? parseMarkup(String s) {
  final v = double.tryParse(s.trim().replaceAll(',', '.'));
  return v != null && v >= 0 && v <= 1000 ? v : null;
}

/// Narzut wynikający z obu cen, albo pusty tekst, gdy nie da się policzyć.
String markupText(int? buy, int? price) {
  if (buy == null || buy <= 0 || price == null || price < buy) return '';
  return ((price / buy - 1) * 100)
      .toStringAsFixed(1)
      .replaceFirst(RegExp(r'\.0$'), '')
      .replaceAll('.', ',');
}

String moneyText(int? gr) => gr == null ? '' : (gr / 100).toStringAsFixed(2);

/// Przelicza pola po zmianie jednego z nich. Kolejność: zakup, narzut, cena.
(String markup, String price) recalculate(
  int changed,
  String buyText,
  String markupValue,
  String priceText,
) {
  final buy = parseMoney(buyText);
  if (changed == 2) return (markupText(buy, parseMoney(priceText)), priceText);
  final markup = parseMarkup(markupValue);
  if (buy == null || markup == null) return (markupValue, priceText);
  return (markupValue, moneyText(sellPrice(buy, markup)));
}
