import 'package:obwod/core/data/cache.dart';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';

class Client {
  Client({String? id, this.name = '', this.phone = '', this.address = ''})
    : id = id ?? newId();
  final String id;
  String name, phone, address;
}

class ClientRepo {
  ClientRepo(this.db);
  final Database db;

  Client _from(Row r) => Client(
    id: r['id'] as String,
    name: r['name'] as String,
    phone: r['phone'] as String,
    address: r['address'] as String,
  );

  /// Posortowane po nazwie.
  List<Row> _rows() => memo(db, 'clients', () {
    final rows = db.select('SELECT * FROM clients WHERE deleted=0').toList();
    final keys = {for (final r in rows) r: (r['name'] as String).toLowerCase()};
    return rows..sort((a, b) => keys[a]!.compareTo(keys[b]!));
  });

  List<Client> all() => _rows().map(_from).toList();

  /// Nazwy wszystkich klientów po id, do list i wyszukiwania.
  Map<String, String> names() => memo(
    db,
    'client names',
    () => {for (final r in _rows()) r['id'] as String: r['name'] as String},
  );

  Client? byId(String? id) => id == null
      ? null
      : db
            .select('SELECT * FROM clients WHERE id=?', [id])
            .map(_from)
            .firstOrNull;

  void save(Client c) => db.execute(
    'INSERT OR REPLACE INTO clients(id,name,phone,address,updated_at,deleted) VALUES(?,?,?,?,?,0)',
    [c.id, c.name, c.phone, c.address, now()],
  );

  void delete(String id) => db.execute(
    'UPDATE clients SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
