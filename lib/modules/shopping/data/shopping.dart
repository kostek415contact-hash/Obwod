import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

/// Pozycja listy zakupów. Bez klienta trafia na listę ogólną.
class ShopItem {
  ShopItem({
    String? id,
    this.clientId,
    required this.name,
    this.unit = 'szt.',
    this.qty = 1000,
    this.done = false,
    this.doneAt,
    this.archived = false,
  }) : id = id ?? newId();
  final String id;
  String? clientId;
  String name, unit;

  /// W tysięcznych częściach jednostki, jak w wycenach.
  int qty;
  bool done;

  /// Kiedy odhaczono jako kupione.
  int? doneAt;

  /// Schowane z listy, zostaje w historii klienta.
  bool archived;
}

class ShoppingRepo {
  ShoppingRepo(this.db);
  final Database db;

  ShopItem _from(Row r) => ShopItem(
    id: r['id'] as String,
    clientId: r['client_id'] as String?,
    name: r['name'] as String,
    unit: r['unit'] as String,
    qty: r['qty'] as int,
    done: r['done'] == 1,
    doneAt: r['done_at'] as int?,
    archived: r['archived'] == 1,
  );

  /// Do kupienia na górze, kupione na dole.
  List<ShopItem> all() =>
      db
          .select(
            'SELECT * FROM shopping WHERE deleted=0 AND COALESCE(archived,0)=0',
          )
          .map(_from)
          .toList()
        ..sort(
          (a, b) => a.done == b.done
              ? fold(a.name).compareTo(fold(b.name))
              : (a.done ? 1 : -1),
        );

  /// Kupione pozycje klienta, także schowane z listy; od najnowszych.
  List<ShopItem> history(String clientId) => db
      .select(
        'SELECT * FROM shopping WHERE deleted=0 AND done=1 AND client_id=? ORDER BY done_at DESC, name',
        [clientId],
      )
      .map(_from)
      .toList();

  void save(ShopItem i) {
    i.doneAt = i.done ? i.doneAt ?? now() : null;
    db.execute(
      'INSERT OR REPLACE INTO shopping(id,client_id,name,unit,qty,done,done_at,archived,updated_at,deleted) VALUES(?,?,?,?,?,?,?,?,?,0)',
      [
        i.id,
        i.clientId,
        i.name,
        i.unit,
        i.qty,
        i.done ? 1 : 0,
        i.doneAt,
        i.archived ? 1 : null,
        now(),
      ],
    );
  }

  void archive(ShopItem i) => save(i..archived = true);

  /// Ta sama niekupiona pozycja na tej samej liście zwiększa ilość.
  void add(ShopItem item) {
    final same = _open(item.clientId, item.name, item.unit);
    if (same.isEmpty) {
      save(item);
    } else {
      save(same.first..qty += item.qty);
    }
  }

  /// Niekupione pozycje tego materiału na danej liście.
  Iterable<ShopItem> _open(String? client, String name, String unit) =>
      all().where(
        (i) =>
            !i.done &&
            i.clientId == client &&
            i.unit == unit &&
            fold(i.name) == fold(name),
      );

  int quantity(String? client, String name, String unit) =>
      _open(client, name, unit).fold(0, (s, i) => s + i.qty);

  /// Odejmuje jedną sztukę (metr); przy zerze pozycja znika.
  void takeOne(String? client, String name, String unit) {
    final item = _open(client, name, unit).firstOrNull;
    if (item == null) return;
    if (item.qty <= 1000) {
      delete(item.id);
    } else {
      save(item..qty -= 1000);
    }
  }

  /// Materiały z wyceny. Pozycja listy ma id pozycji wyceny, więc ponowne
  /// dodanie poprawia ilość zamiast ją dublować. Zwraca liczbę pozycji.
  int addQuote(Quote q) {
    final known = {
      for (final i
          in db.select('SELECT * FROM shopping WHERE deleted=0').map(_from))
        i.id: i,
    };
    final lines = q.lines.where((l) => l.kind == ItemKind.material).toList();
    for (final l in lines) {
      if (known[l.id]?.archived ?? false) continue; // już kupione
      save(
        ShopItem(
          id: l.id,
          clientId: q.clientId,
          name: l.name,
          unit: l.unit,
          qty: l.qty,
          done: known[l.id]?.done ?? false,
          doneAt: known[l.id]?.doneAt,
        ),
      );
    }
    return lines.length;
  }

  void delete(String id) => db.execute(
    'UPDATE shopping SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
