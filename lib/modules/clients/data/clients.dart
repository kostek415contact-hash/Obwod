import 'package:obwod/core/data/cache.dart';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';

class Client {
  Client({
    String? id,
    this.name = '',
    this.phone = '',
    this.address = '',
    this.email = '',
    this.zip = '',
    this.city = '',
    this.notes = '',
    this.company = false,
    this.nip = '',
  }) : id = id ?? newId();
  final String id;

  /// [address] to ulica i numer (w starych wpisach cały adres).
  String name, phone, address, email, zip, city, notes, nip;
  bool company;

  /// Nazwa do list i nagłówków; żadne pole klienta nie jest wymagane.
  String get title => name.isEmpty ? noName : name;
  static const noName = 'Klient bez nazwy';

  String get fullAddress {
    // na wsi bez ulic sam numer: „Wieś 57”, inaczej mapy go nie znajdą
    final street = city.isNotEmpty && _houseNumber.hasMatch(address)
        ? '$city $address'
        : address;
    final code = _zipDigits.hasMatch(zip)
        ? zip.replaceFirstMapped(_zipDigits, (m) => '${m[1]}-${m[2]}')
        : zip;
    return [street, '$code $city'.trim()].where((s) => s.isNotEmpty).join(', ');
  }

  static final _houseNumber = RegExp(r'^\d+ ?[a-zA-Z]?(/\d+[a-zA-Z]?)?$');
  static final _zipDigits = RegExp(r'^(\d\d)[ .\-]?(\d{3})$');

  /// Po czym klienta można wyszukać.
  String get searchText => '$name $fullAddress $phone $email $notes';
}

class ClientRepo {
  ClientRepo(this.db);
  final Database db;

  /// Klienci widoczni dla zalogowanej osoby; null to wszyscy.
  Set<String>? Function()? scope;

  /// Zapamiętuje klienta dodanego tutaj przez osobę z zawężonym widokiem.
  void Function(String id)? added;

  Client _from(Row r) => Client(
    id: r['id'] as String,
    name: r['name'] as String,
    phone: r['phone'] as String,
    address: r['address'] as String,
    email: r['email'] as String? ?? '',
    zip: r['zip'] as String? ?? '',
    city: r['city'] as String? ?? '',
    notes: r['notes'] as String? ?? '',
    company: r['company'] == 1,
    nip: r['nip'] as String? ?? '',
  );

  /// Posortowane po nazwie.
  List<Row> _rows() => memo(db, 'clients', () {
    final rows = db.select('SELECT * FROM clients WHERE deleted=0').toList();
    final keys = {for (final r in rows) r: (r['name'] as String).toLowerCase()};
    return rows..sort((a, b) => keys[a]!.compareTo(keys[b]!));
  });

  List<Client> all() {
    final only = scope?.call();
    return [
      for (final r in _rows())
        if (only == null || only.contains(r['id'])) _from(r),
    ];
  }

  /// Nazwy wszystkich klientów po id, do list i wyszukiwania.
  Map<String, String> names() => memo(
    db,
    'client names',
    () => {for (final r in _rows()) r['id'] as String: _from(r).title},
  );

  Client? byId(String? id) => id == null
      ? null
      : db
            .select('SELECT * FROM clients WHERE id=?', [id])
            .map(_from)
            .firstOrNull;

  void save(Client c) {
    if (scope?.call() != null && byId(c.id) == null) added?.call(c.id);
    _write(c);
  }

  void _write(Client c) => db.execute(
    'INSERT OR REPLACE INTO clients(id,name,phone,address,email,zip,city,notes,company,nip,updated_at,deleted) '
    'VALUES(?,?,?,?,?,?,?,?,?,?,?,0)',
    [
      c.id,
      c.name,
      c.phone,
      c.address,
      // puste zostają NULL, żeby stare wpisy nie wyglądały na zmienione
      for (final v in [c.email, c.zip, c.city, c.notes]) v.isEmpty ? null : v,
      c.company ? 1 : null,
      c.nip.isEmpty ? null : c.nip,
      now(),
    ],
  );

  void delete(String id) => db.execute(
    'UPDATE clients SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
