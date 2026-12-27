import 'package:obwod/core/data/cache.dart';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

enum MoveKind {
  receive('Przyjęcie'),
  issue('Wydanie'),
  reserve('Rezerwacja');

  const MoveKind(this.label);
  final String label;
}

/// Jeden ruch w magazynie. Stan to suma ruchów, więc historia się nie gubi,
/// a zmiany z dwóch telefonów się nie nadpisują. Ilość w tysięcznych;
/// ujemna rezerwacja to jej zwolnienie.
class StockMove {
  StockMove({
    String? id,
    required this.itemId,
    required this.name,
    required this.unit,
    required this.kind,
    required this.qty,
    this.clientId,
    this.note = '',
    int? day,
  }) : id = id ?? newId(),
       day = day ?? now();
  final String id, itemId, name, unit, note;
  final MoveKind kind;
  final int qty, day;
  final String? clientId;
}

/// Stan materiału w magazynie.
class Level {
  int stock = 0, reserved = 0;
  int get available => stock - reserved;

  String describe(String unit) => [
    'stan ${formatQty(stock)} $unit',
    if (reserved > 0) 'zarezerwowane ${formatQty(reserved)}',
    if (reserved > 0) 'wolne ${formatQty(available)}',
  ].join(' · ');
}

Level levelOf(Iterable<StockMove> moves) {
  final level = Level();
  // rezerwacje liczone osobno, bo usunięty wpis nie może dać ujemnych
  final reserved = <String?, int>{};
  for (final m in moves) {
    switch (m.kind) {
      case MoveKind.receive:
        level.stock += m.qty;
      case MoveKind.issue:
        level.stock -= m.qty;
      case MoveKind.reserve:
        reserved[m.clientId] = (reserved[m.clientId] ?? 0) + m.qty;
    }
  }
  for (final qty in reserved.values) {
    if (qty > 0) level.reserved += qty;
  }
  return level;
}

class StockRepo {
  StockRepo(this.db);
  final Database db;

  StockMove _from(Row r) => StockMove(
    id: r['id'] as String,
    itemId: r['item_id'] as String,
    name: r['name'] as String,
    unit: r['unit'] as String,
    kind: MoveKind.values.byName(r['kind'] as String),
    qty: r['qty'] as int,
    clientId: r['client_id'] as String?,
    note: r['note'] as String,
    day: r['day'] as int,
  );

  /// Od najnowszych.
  List<StockMove> all() => memo(
    db,
    'stock',
    () => db.select(
      'SELECT * FROM stock_moves WHERE deleted=0 ORDER BY day DESC',
    ),
  ).map(_from).toList();

  List<StockMove> ofItem(String itemId) => [
    for (final r
        in groupedRows(
              db,
              'SELECT * FROM stock_moves WHERE deleted=0 ORDER BY day DESC',
              'item_id',
            )[itemId] ??
            const <Row>[])
      _from(r),
  ];

  Level level(String itemId) => levelOf(ofItem(itemId));

  void save(StockMove m) => db.execute(
    'INSERT OR REPLACE INTO stock_moves(id,item_id,name,unit,kind,qty,client_id,note,day,updated_at,deleted) '
    'VALUES(?,?,?,?,?,?,?,?,?,?,0)',
    [
      m.id,
      m.itemId,
      m.name,
      m.unit,
      m.kind.name,
      m.qty,
      m.clientId,
      m.note,
      m.day,
      now(),
    ],
  );

  void delete(String id) => db.execute(
    'UPDATE stock_moves SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );

  StockMove _move(
    PriceItem item,
    MoveKind kind,
    int qty, {
    String? id,
    String? clientId,
    String note = '',
  }) => StockMove(
    id: id,
    itemId: item.id,
    name: item.name,
    unit: item.unit,
    kind: kind,
    qty: qty,
    clientId: clientId,
    note: note,
  );

  void add(
    PriceItem item,
    MoveKind kind,
    int qty, {
    String? clientId,
    String note = '',
  }) {
    save(_move(item, kind, qty, clientId: clientId, note: note));
    if (kind != MoveKind.issue || clientId == null) return;
    // wydanie klientowi zdejmuje jego rezerwację
    final reserved = levelOf(
      ofItem(item.id).where((m) => m.clientId == clientId),
    ).reserved;
    final release = qty < reserved ? qty : reserved;
    if (release > 0) {
      save(
        _move(
          item,
          MoveKind.reserve,
          -release,
          clientId: clientId,
          note: 'zwolnione przy wydaniu',
        ),
      );
    }
  }

  /// Cofa [qty] z rezerwacji klienta, od najnowszych wpisów. Zmniejsza same
  /// rezerwacje, więc ponowne użycie wyceny potrafi je przywrócić.
  void cancel(String itemId, String? clientId, int qty) {
    var left = qty;
    final level = levelOf(ofItem(itemId).where((m) => m.clientId == clientId))
        .reserved;
    if (left > level) left = level;
    for (final m in ofItem(itemId)) {
      if (left <= 0) break;
      if (m.clientId != clientId || m.kind != MoveKind.reserve || m.qty <= 0) {
        continue;
      }
      final taken = m.qty < left ? m.qty : left;
      left -= taken;
      save(
        StockMove(
          id: m.id,
          itemId: m.itemId,
          name: m.name,
          unit: m.unit,
          kind: m.kind,
          qty: m.qty - taken,
          clientId: m.clientId,
          note: 'cofnięte ${formatQty(taken)} ${m.unit}',
          day: m.day,
        ),
      );
    }
  }

  /// Ustawia stan po przeliczeniu, dopisując samą różnicę.
  void count(PriceItem item, int qty) {
    final difference = qty - level(item.id).stock;
    if (difference == 0) return;
    add(
      item,
      difference > 0 ? MoveKind.receive : MoveKind.issue,
      difference.abs(),
      note: 'inwentaryzacja',
    );
  }

  /// Rezerwuje materiały z wyceny, które są w cenniku. Id ruchu pochodzi od
  /// pozycji, więc ponowne użycie poprawia ilość zamiast ją dublować.
  ({int done, List<String> unknown}) reserveQuote(
    Quote q,
    List<PriceItem> items,
  ) {
    var done = 0;
    final unknown = <String>[];
    for (final l in q.lines.where((l) => l.kind == ItemKind.material)) {
      final item = items
          .where(
            (i) =>
                i.kind == ItemKind.material &&
                i.unit == l.unit &&
                fold(i.name) == fold(l.name),
          )
          .firstOrNull;
      if (item == null) {
        unknown.add(l.name);
        continue;
      }
      save(
        _move(
          item,
          MoveKind.reserve,
          l.qty,
          id: 'r${l.id}',
          clientId: q.clientId,
          note: 'z wyceny ${q.title}'.trim(),
        ),
      );
      done++;
    }
    return (done: done, unknown: unknown);
  }
}
