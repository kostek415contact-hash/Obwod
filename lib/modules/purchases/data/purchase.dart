import 'package:obwod/core/app.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';
import 'package:obwod/modules/pricelist/data/markup.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/stock/data/restock.dart';
import 'package:obwod/modules/stock/data/stock.dart';
import 'package:obwod/modules/purchases/data/receipt_parser.dart';

/// Pozycja dokumentu razem z tym, co z nią zrobić.
class PurchaseRow {
  PurchaseRow(this.line);
  final DocLine line;

  /// Materiał z cennika; null razem z [create] = false to brak decyzji.
  PriceItem? item;
  bool create = false;

  /// Kody zeskanowane przy tej pozycji.
  final codes = <ItemCode>[];

  bool get decided => create || item != null;

  List<String> get symbols => symbolsIn(line.name);
}

/// Dopasowanie pewne: po kodzie, zapamiętanej albo identycznej nazwie.
PriceItem? sureMatch(Iterable<PriceItem> items, DocLine line) {
  final materials = items.where((i) => i.kind == ItemKind.material).toList();
  for (final s in symbolsIn(line.name)) {
    final found = findCode(materials, s);
    if (found != null) return found.item;
  }
  return findAlias(materials, line.name) ??
      materials.where((i) => fold(i.name) == fold(line.name)).firstOrNull;
}

/// Cena netto z ceny na dokumencie (VAT 23%).
int netPrice(int price, {required bool gross}) =>
    gross ? (price * 100 / 123).round() : price;

/// Czy pozycje z cenami netto dają sumę brutto z dokumentu (VAT 23%).
/// Zaokrąglenia mogą się różnić o grosz na pozycji.
bool isNetSum(int sum, int total, int lines) =>
    sum > 0 && (total - (sum * 1.23).round()).abs() <= (lines < 2 ? 2 : lines);

const purchaseNote = 'z zakupu';

/// Czy wszystkie te pozycje były już przyjęte z zakupu w ostatnich 60 dniach,
/// czyli pewnie ten sam dokument drugi raz.
bool alreadyReceived(AppData app, List<PurchaseRow> rows) {
  final since = now() - const Duration(days: 60).inMilliseconds;
  final earlier = app.stock
      .all()
      .where((m) => m.note == purchaseNote && m.day >= since)
      .toList();
  if (rows.isEmpty) return false;
  for (final row in rows) {
    final i = earlier.indexWhere(
      (m) => m.itemId == row.item?.id && m.qty == row.line.qty,
    );
    if (i < 0) return false;
    earlier.removeAt(i);
  }
  return true;
}

/// Przyjmuje pozycje na magazyn: zakłada nowe materiały, poprawia ceny zakupu
/// i zapamiętuje kody oraz nazwy z dokumentu.
void receive(AppData app, List<PurchaseRow> rows, {required bool gross}) {
  final markup = parseMarkup(app.settings.get('markup')) ?? 0;
  for (final row in rows) {
    final line = row.line;
    final net = netPrice(line.unitPrice, gross: gross);
    final all = app.prices.all();
    final known = row.create
        ? materialFor(all, line.name, line.unit)
        // świeży odczyt: ten sam materiał mógł być w poprzedniej pozycji
        : all.where((i) => i.id == row.item!.id).firstOrNull ?? row.item;
    final item =
        known ??
        PriceItem(
          kind: ItemKind.material,
          name: line.name,
          unit: line.unit,
          price: sellPrice(net, markup),
        );
    item.buyPrice = net;
    for (final s in row.symbols) {
      item.code = addCode(item.code, s);
    }
    for (final c in row.codes) {
      item.code = addCode(item.code, c.code, pack: c.pack);
    }
    if (row.symbols.isEmpty && fold(item.name) != fold(line.name)) {
      item.code = addAlias(item.code, line.name);
    }
    app.prices.save(item);
    app.stock.add(item, MoveKind.receive, line.qty, note: purchaseNote);
  }
}
