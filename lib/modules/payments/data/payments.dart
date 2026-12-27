import 'package:obwod/core/data/cache.dart';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';

/// Wpłata klienta do konkretnej wyceny. Kwota w groszach.
class Payment {
  Payment({
    String? id,
    required this.quoteId,
    required this.day,
    required this.amount,
    this.note = '',
    this.cost,
  }) : id = id ?? newId();
  final String id;
  final String quoteId;
  int day, amount;
  String note;

  /// Koszt zlecenia (wtedy [amount] to zero). Leży razem z płatnościami, bo
  /// serwer pokazuje je tylko właścicielowi.
  int? cost;
}

class PaymentRepo {
  PaymentRepo(this.db);
  final Database db;

  List<Payment> ofQuote(String quoteId) =>
      _entries(quoteId).where((p) => p.cost == null).toList();

  List<Payment> costs(String quoteId) =>
      _entries(quoteId).where((p) => p.cost != null).toList();

  List<Payment> _entries(String quoteId) => [
    for (final r
        in groupedRows(
              db,
              'SELECT * FROM payments WHERE deleted=0 ORDER BY day',
              'quote_id',
            )[quoteId] ??
            const <Row>[])
      Payment(
        id: r['id'] as String,
        quoteId: r['quote_id'] as String,
        day: r['day'] as int,
        amount: r['amount'] as int,
        note: r['note'] as String,
        cost: r['cost'] as int?,
      ),
  ];

  int paid(String quoteId) =>
      ofQuote(quoteId).fold(0, (sum, p) => sum + p.amount);

  void save(Payment p) => db.execute(
    'INSERT OR REPLACE INTO payments(id,quote_id,day,amount,note,cost,updated_at,deleted) '
    'VALUES(?,?,?,?,?,?,?,0)',
    [p.id, p.quoteId, p.day, p.amount, p.note, p.cost, now()],
  );

  void delete(String id) => db.execute(
    'UPDATE payments SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
