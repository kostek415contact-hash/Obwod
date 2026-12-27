import 'package:sqlite3/sqlite3.dart';

import '../../core/database.dart';
import '../pricelist/pricelist.dart';

/// Pozycja wyceny jest KOPIĄ pozycji cennika: późniejsza zmiana
/// cennika nie zmienia zapisanych wycen.
class QuoteLine {
  QuoteLine({
    String? id,
    required this.kind,
    required this.name,
    required this.unit,
    required this.price,
    this.qty = 1000,
  }) : id = id ?? newId();
  QuoteLine.fromItem(PriceItem i)
    : this(kind: i.kind, name: i.name, unit: i.unit, price: i.price);
  final String id;
  final ItemKind kind;
  String name, unit;
  int price, qty;
  int get value => (price * qty / 1000).round();
}

class Quote {
  Quote({
    String? id,
    this.clientId,
    this.title = '',
    int? createdAt,
    this.vat = 23,
    this.discountPercent = 0,
    this.discountAmount = 0,
    this.draft = false,
    List<QuoteLine>? lines,
  }) : id = id ?? newId(),
       createdAt = createdAt ?? now(),
       lines = lines ?? [];
  final String id;
  String? clientId;
  String title;
  final int createdAt;
  int vat;

  /// Rabat liczony tylko od robocizny: albo procent, albo kwota.
  int discountPercent, discountAmount;
  final List<QuoteLine> lines;

  /// Szkic pracownika czekający na zatwierdzenie przez właściciela.
  bool draft;

  int sum(ItemKind k) =>
      lines.where((l) => l.kind == k).fold(0, (s, l) => s + l.value);
  int get labor => sum(ItemKind.labor);
  int get material => sum(ItemKind.material);
  int get discount {
    final d = discountAmount > 0
        ? discountAmount
        : (labor * discountPercent / 100).round();
    return d.clamp(0, labor);
  }

  int get net => labor + material - discount;
  int get vatValue => (net * vat / 100).round();
  int get gross => net + vatValue;
}

class QuoteRepo {
  QuoteRepo(this.db);
  final Database db;

  Quote _from(Row r) => Quote(
    id: r['id'] as String,
    clientId: r['client_id'] as String?,
    title: r['title'] as String,
    createdAt: r['created_at'] as int,
    vat: r['vat'] as int,
    discountPercent: r['discount_percent'] as int,
    discountAmount: r['discount_amount'] as int,
    draft: r['draft'] == 1,
    lines: db
        .select(
          'SELECT * FROM quote_lines WHERE quote_id=? AND deleted=0 ORDER BY position',
          [r['id']],
        )
        .map(
          (l) => QuoteLine(
            id: l['id'] as String,
            kind: ItemKind.values.byName(l['kind'] as String),
            name: l['name'] as String,
            unit: l['unit'] as String,
            price: l['price'] as int,
            qty: l['qty'] as int,
          ),
        )
        .toList(),
  );

  List<Quote> all() => db
      .select('SELECT * FROM quotes WHERE deleted=0 ORDER BY created_at DESC')
      .map(_from)
      .toList();

  void save(Quote q) {
    final t = now();
    db.execute('BEGIN');
    db.execute(
      'INSERT OR REPLACE INTO quotes(id,client_id,title,created_at,vat,discount_percent,discount_amount,draft,updated_at,deleted) VALUES(?,?,?,?,?,?,?,?,?,0)',
      [
        q.id,
        q.clientId,
        q.title,
        q.createdAt,
        q.vat,
        q.discountPercent,
        q.discountAmount,
        q.draft ? 1 : null,
        t,
      ],
    );
    db.execute(
      'UPDATE quote_lines SET deleted=1, updated_at=? WHERE quote_id=? AND deleted=0',
      [t, q.id],
    );
    for (var i = 0; i < q.lines.length; i++) {
      final l = q.lines[i];
      db.execute(
        'INSERT OR REPLACE INTO quote_lines(id,quote_id,kind,name,unit,price,qty,position,updated_at,deleted) VALUES(?,?,?,?,?,?,?,?,?,0)',
        [l.id, q.id, l.kind.name, l.name, l.unit, l.price, l.qty, i, t],
      );
    }
    db.execute('COMMIT');
  }

  void delete(String id) => db.execute(
    'UPDATE quotes SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
