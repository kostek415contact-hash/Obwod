import 'package:obwod/core/data/cache.dart';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/protocols/data/signature.dart';

/// Jednostka, po której poznać dopisany koszt (dojazd, pomocnik). To zwykły
/// wiersz robocizny, więc starsze wersje programu też go pokażą i nie zgubią.
const costUnit = 'koszt';

/// Koszt, który też podlega rabatowi.
const discountedCostUnit = 'koszt z rabatem';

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
    this.buyPrice,
  }) : id = id ?? newId();

  /// Koszt doliczany klientowi: jedna sztuka za [amount] netto.
  QuoteLine.cost(String name, int amount, {bool discounted = false})
    : this(
        kind: ItemKind.labor,
        name: name.isEmpty ? 'Koszt' : name,
        unit: discounted ? discountedCostUnit : costUnit,
        price: amount,
      );
  QuoteLine.fromItem(PriceItem i)
    : this(
        kind: i.kind,
        name: i.name,
        unit: i.unit,
        price: i.price,
        buyPrice: i.buyPrice,
      );
  final String id;
  final ItemKind kind;
  String name, unit;
  int price, qty;

  /// Cena zakupu z chwili dodania, do liczenia zysku. Nie trafia na PDF.
  int? buyPrice;
  int get value => (price * qty / 1000).round();
  bool get isCost => unit == costUnit || unit == discountedCostUnit;
  bool get isDiscountedCost => unit == discountedCostUnit;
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
    this.signature = '',
    this.invoice = '',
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

  /// Zapisany podpis klienta albo pusty napis.
  String signature;

  /// Numer faktury wystawionej poza programem, pusty gdy jej nie ma.
  String invoice;

  /// „23%”, a dla stawki 0 „zw.” (program nie stosuje stawki 0%).
  String get vatLabel => vat == 0 ? 'zw.' : '$vat%';

  /// Odcisk tego, co klient akceptuje.
  String get fingerprint => Signature.fingerprint({
    'client': clientId,
    'title': title,
    'vat': vat,
    'percent': discountPercent,
    'amount': discountAmount,
    'lines': [
      for (final l in lines) [l.kind.name, l.name, l.unit, l.price, l.qty],
    ],
  });

  /// Podpis, o ile wycena nie zmieniła się od jego złożenia.
  Signature? get signed {
    if (signature.isEmpty) return null;
    final s = Signature.decode(signature);
    return s?.print == fingerprint ? s : null;
  }

  Iterable<QuoteLine> linesOf(ItemKind k) =>
      lines.where((l) => l.kind == k && !l.isCost);
  Iterable<QuoteLine> get costs => lines.where((l) => l.isCost);
  int sum(ItemKind k) => linesOf(k).fold(0, (s, l) => s + l.value);

  /// Dopisane koszty, osobno od robocizny.
  int get extra => costs.fold(0, (s, l) => s + l.value);
  int get labor => sum(ItemKind.labor);

  /// Od czego liczy się rabat: robocizna i koszty „z rabatem”.
  int get discountBase =>
      labor +
      costs.where((l) => l.isDiscountedCost).fold(0, (s, l) => s + l.value);
  int get material => sum(ItemKind.material);
  int get discount {
    final d = discountAmount > 0
        ? discountAmount
        : (discountBase * discountPercent / 100).round();
    return d.clamp(0, discountBase);
  }

  int get net => labor + material + extra - discount;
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
    signature: r['signature'] as String? ?? '',
    invoice: r['invoice'] as String? ?? '',
    lines: [
      for (final l
          in groupedRows(
                db,
                'SELECT * FROM quote_lines WHERE deleted=0 ORDER BY position',
                'quote_id',
              )[r['id']] ??
              const <Row>[])
        QuoteLine(
          id: l['id'] as String,
          kind: ItemKind.values.byName(l['kind'] as String),
          name: l['name'] as String,
          unit: l['unit'] as String,
          price: l['price'] as int,
          qty: l['qty'] as int,
          buyPrice: l['buy_price'] as int?,
        ),
    ],
  );

  /// Klienci widoczni dla zalogowanej osoby; null to wszyscy.
  Set<String>? Function()? scope;

  List<Quote> all() {
    final only = scope?.call();
    return [
      for (final r in memo(
        db,
        'quotes',
        () => db.select(
          'SELECT * FROM quotes WHERE deleted=0 ORDER BY created_at DESC',
        ),
      ))
        if (only == null ||
            r['client_id'] == null ||
            only.contains(r['client_id']))
          _from(r),
    ];
  }

  void save(Quote q) {
    final t = now();
    db.execute('BEGIN');
    db.execute(
      'INSERT OR REPLACE INTO quotes(id,client_id,title,created_at,vat,discount_percent,discount_amount,draft,signature,invoice,updated_at,deleted) VALUES(?,?,?,?,?,?,?,?,?,?,?,0)',
      [
        q.id,
        q.clientId,
        q.title,
        q.createdAt,
        q.vat,
        q.discountPercent,
        q.discountAmount,
        q.draft ? 1 : null,
        q.signature.isEmpty ? null : q.signature,
        q.invoice.isEmpty ? null : q.invoice,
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
        'INSERT OR REPLACE INTO quote_lines(id,quote_id,kind,name,unit,price,qty,buy_price,position,updated_at,deleted) VALUES(?,?,?,?,?,?,?,?,?,?,0)',
        [
          l.id,
          q.id,
          l.kind.name,
          l.name,
          l.unit,
          l.price,
          l.qty,
          l.buyPrice,
          i,
          t,
        ],
      );
    }
    db.execute('COMMIT');
  }

  void delete(String id) => db.execute(
    'UPDATE quotes SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
