import 'package:obwod/core/data/cache.dart';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';

enum ItemKind {
  labor('Robocizna'),
  material('Materiały');

  const ItemKind(this.label);
  final String label;
}

class PriceItem {
  PriceItem({
    String? id,
    this.kind = ItemKind.labor,
    this.name = '',
    this.unit = 'szt.',
    this.price = 0,
    this.buyPrice,
    this.code = '',
    this.minQty,
  }) : id = id ?? newId();
  final String id;
  ItemKind kind;
  String name, unit, code;
  int price;
  int? buyPrice;

  /// Ile ma być w magazynie (tysięczne części jednostki); null to bez limitu.
  int? minQty;
}

class ImportResult {
  ImportResult(this.items, this.badLines);
  final List<PriceItem> items;
  final List<int> badLines;
}

/// Wiersze "nazwa;jednostka;cena[;materiał]" (także rozdzielone tabulatorem).
ImportResult parseImport(String text, ItemKind defaultKind) {
  final items = <PriceItem>[];
  final bad = <int>[];
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].trim().isEmpty) continue;
    final f = lines[i].split(RegExp(r'[;\t]')).map((s) => s.trim()).toList();
    final price = f.length >= 3 ? parseMoney(f[2]) : null;
    if (price == null || f[0].isEmpty) {
      bad.add(i + 1);
      continue;
    }
    final kind = f.length > 3 && f[3].isNotEmpty
        ? (fold(f[3]).startsWith('mat') ? ItemKind.material : ItemKind.labor)
        : defaultKind;
    items.add(
      PriceItem(
        kind: kind,
        name: f[0],
        unit: f[1].isEmpty ? 'szt.' : f[1],
        price: price,
      ),
    );
  }
  return ImportResult(items, bad);
}

class PriceRepo {
  PriceRepo(this.db);
  final Database db;

  /// Materiał o tym kodzie kreskowym.
  PriceItem? byCode(String code) => findCode(all(), code)?.item;

  /// Posortowane po nazwie bez polskich znaków (liczone raz po zmianie).
  List<Row> _rows() => memo(db, 'items', () {
    final rows = db.select('SELECT * FROM items WHERE deleted=0').toList();
    final keys = {for (final r in rows) r: fold(r['name'] as String)};
    return rows..sort((a, b) => keys[a]!.compareTo(keys[b]!));
  });

  List<PriceItem> all() => [
    for (final r in _rows())
      PriceItem(
        id: r['id'] as String,
        kind: ItemKind.values.byName(r['kind'] as String),
        name: r['name'] as String,
        unit: r['unit'] as String,
        price: r['price'] as int,
        buyPrice: r['buy_price'] as int?,
        code: r['code'] as String,
        minQty: r['min_qty'] as int?,
      ),
  ];

  void save(PriceItem i) => db.execute(
    'INSERT OR REPLACE INTO items(id,kind,name,unit,price,buy_price,code,min_qty,updated_at,deleted) VALUES(?,?,?,?,?,?,?,?,?,0)',
    [
      i.id,
      i.kind.name,
      i.name,
      i.unit,
      i.price,
      i.buyPrice,
      i.code,
      i.minQty,
      now(),
    ],
  );

  void delete(String id) => db.execute(
    'UPDATE items SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );

  /// Zmiana wszystkich cen sprzedaży danego rodzaju o procent.
  void changeByPercent(ItemKind kind, double percent) {
    db.execute('BEGIN');
    for (final i in all().where((i) => i.kind == kind)) {
      i.price = (i.price * (100 + percent) / 100).round();
      save(i);
    }
    db.execute('COMMIT');
  }
}
