import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/stock/data/restock.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Zysk z wyceny: netto minus materiały po cenach zakupu i dopisane koszty.
typedef Profit = ({
  int material,
  int other,
  int profit,

  /// Pozycje liczone po dzisiejszej cenie zakupu (starsze wyceny).
  int estimated,

  /// Materiały bez ceny zakupu: zysk jest o nie zawyżony.
  List<String> unknown,
});

Profit profitOf(Quote q, Iterable<PriceItem> prices, int otherCosts) {
  var material = 0, estimated = 0;
  final unknown = <String>[];
  for (final l in q.lines.where((l) => l.kind == ItemKind.material)) {
    var buy = l.buyPrice;
    if (buy == null) {
      buy = materialFor(prices, l.name, l.unit)?.buyPrice;
      if (buy != null) estimated++;
    }
    if (buy == null) {
      unknown.add(l.name);
    } else {
      material += (buy * l.qty / 1000).round();
    }
  }
  // koszt doliczony klientowi to nadal wydatek
  final other = otherCosts + q.extra;
  return (
    material: material,
    other: other,
    profit: q.net - material - other,
    estimated: estimated,
    unknown: unknown,
  );
}
