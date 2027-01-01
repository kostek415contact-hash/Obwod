import 'package:obwod/app/app_data.dart';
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

  /// Nazwa tak, jak ją przeczytał skaner, jeśli została poprawiona.
  String? read;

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

/// Opis ruchu z zakupu razem z kwotą dokumentu: po niej najpewniej widać ten
/// sam paragon, nawet gdy drugi odczyt przekręci nazwy.
String purchaseNoteFor(int amount) =>
    '$purchaseNote, dokument ${formatMoney(amount)}';

/// Jedno przyjęcie z zakupu: ruchy magazynowe zapisane razem.
typedef Purchase = List<StockMove>;

/// Przyjęte zakupy od najnowszych. Ruchy jednego przyjęcia powstają w tej
/// samej chwili i mają ten sam opis.
List<Purchase> purchases(AppData app) {
  final out = <Purchase>[];
  for (final m in app.stock.all()) {
    if (!m.note.startsWith(purchaseNote)) continue;
    final last = out.isEmpty ? null : out.last.last;
    if (last != null && last.note == m.note && last.day - m.day < 3000) {
      out.last.add(m);
    } else {
      out.add([m]);
    }
  }
  return out;
}

/// Usuwa przyjęcie: stany w magazynie wracają do poprzednich.
void removePurchase(AppData app, Purchase purchase) {
  for (final m in purchase) {
    app.stock.delete(m.id);
  }
}

/// Czy te pozycje były już przyjęte z zakupu w ostatnich 60 dniach, czyli
/// pewnie ten sam dokument drugi raz. Pozycja pasuje, gdy zgadza się ilość
/// i materiał albo cena zakupu, bo drugi odczyt bywa trochę inny. Wystarczy
/// cztery z pięciu.
bool alreadyReceived(
  AppData app,
  List<PurchaseRow> rows, {
  required bool gross,
  int? documentTotal,
}) {
  if (rows.isEmpty) return false;
  final since = now() - const Duration(days: 60).inMilliseconds;
  final earlier = app.stock
      .all()
      .where((m) => m.note.startsWith(purchaseNote) && m.day >= since)
      .toList();
  if (earlier.isEmpty) return false;
  final amount = purchaseNoteFor(documentTotal ?? sumOf(rows));
  if (earlier.any((m) => m.note == amount)) return true;
  final prices = {for (final i in app.prices.all()) i.id: i.buyPrice};
  var found = 0;
  for (final row in rows) {
    final net = netPrice(row.line.stockPrice, gross: gross);
    final i = earlier.indexWhere(
      (m) =>
          m.qty == row.line.stockQty &&
          (m.itemId == row.item?.id || prices[m.itemId] == net),
    );
    if (i < 0) continue;
    earlier.removeAt(i);
    found++;
  }
  return found * 5 >= rows.length * 4;
}

/// Suma pozycji tak, jak stoją na dokumencie.
int sumOf(List<PurchaseRow> rows) =>
    rows.fold(0, (s, r) => s + (r.line.total ?? r.line.computed));

/// Przyjmuje pozycje na magazyn: zakłada nowe materiały, poprawia ceny zakupu
/// i zapamiętuje kody oraz nazwy z dokumentu.
void receive(
  AppData app,
  List<PurchaseRow> rows, {
  required bool gross,
  int? documentTotal,
}) {
  final note = purchaseNoteFor(documentTotal ?? sumOf(rows));
  final markup = parseMarkup(app.settings.get('markup')) ?? 0;
  for (final row in rows) {
    final line = row.line;
    final net = netPrice(line.stockPrice, gross: gross);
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
    app.stock.add(item, MoveKind.receive, line.stockQty, note: note);
  }
}
