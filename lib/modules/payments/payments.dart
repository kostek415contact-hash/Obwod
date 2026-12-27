import 'package:sqlite3/sqlite3.dart';

import '../../core/database.dart';

/// Wpłata klienta do konkretnej wyceny. Kwota w groszach.
class Payment {
  Payment({
    String? id,
    required this.quoteId,
    required this.day,
    required this.amount,
    this.note = '',
  }) : id = id ?? newId();
  final String id;
  final String quoteId;
  int day, amount;
  String note;
}

class PaymentRepo {
  PaymentRepo(this.db);
  final Database db;

  List<Payment> ofQuote(String quoteId) => db
      .select(
        'SELECT * FROM payments WHERE quote_id=? AND deleted=0 ORDER BY day',
        [quoteId],
      )
      .map(
        (r) => Payment(
          id: r['id'] as String,
          quoteId: r['quote_id'] as String,
          day: r['day'] as int,
          amount: r['amount'] as int,
          note: r['note'] as String,
        ),
      )
      .toList();

  int paid(String quoteId) =>
      ofQuote(quoteId).fold(0, (sum, p) => sum + p.amount);

  void save(Payment p) => db.execute(
    'INSERT OR REPLACE INTO payments(id,quote_id,day,amount,note,updated_at,deleted) '
    'VALUES(?,?,?,?,?,?,0)',
    [p.id, p.quoteId, p.day, p.amount, p.note, now()],
  );

  void delete(String id) => db.execute(
    'UPDATE payments SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
