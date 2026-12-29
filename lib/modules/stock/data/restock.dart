import 'package:obwod/core/data/cache.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/stock/data/stock.dart';

/// Materiał, którego brakuje: do minimum albo do pokrycia rezerwacji.
class Shortage {
  Shortage(this.item, this.level, this.missing);
  final PriceItem item;
  final Level level;

  /// Ile dopisać do ogólnej listy zakupów.
  final int missing;
}

/// Materiały o tej nazwie i jednostce co pozycja listy zakupów.
PriceItem? materialFor(Iterable<PriceItem> items, String name, String unit) =>
    items
        .where(
          (i) =>
              i.kind == ItemKind.material &&
              i.unit == unit &&
              fold(i.name) == fold(name),
        )
        .firstOrNull;

/// Stany wszystkich materiałów, które miały jakiś ruch.
Map<String, Level> stockLevels(AppData app) {
  final moves = <String, List<StockMove>>{};
  for (final m in app.stock.all()) {
    moves.putIfAbsent(m.itemId, () => []).add(m);
  }
  return {for (final e in moves.entries) e.key: levelOf(e.value)};
}

/// Braki pomniejszone o to, co już jest na ogólnej liście zakupów.
List<Shortage> shortages(AppData app) =>
    memo(app.db, 'shortages', () => _shortages(app));

List<Shortage> _shortages(AppData app) {
  final levels = stockLevels(app);
  final list = app.shopping.all().where((i) => i.clientId == null).toList();
  final listed = <(String, String), int>{};
  for (final i in list) {
    final key = (i.unit, fold(i.name));
    listed[key] = (listed[key] ?? 0) + i.qty;
  }
  final result = <Shortage>[];
  for (final item in app.prices.all()) {
    if (item.kind != ItemKind.material) continue;
    final level = levels[item.id] ?? Level();
    var missing = (item.minQty ?? 0) - level.available;
    // nazwę przygotowujemy do porównania tylko, gdy w ogóle czegoś brakuje
    if (missing > 0) missing -= listed[(item.unit, fold(item.name))] ?? 0;
    if (missing > 0) result.add(Shortage(item, level, missing));
  }
  return result;
}
