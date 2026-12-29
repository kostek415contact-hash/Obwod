import 'package:sqlite3/sqlite3.dart';

/// Liczniki zmian w tabelach, prowadzone przez tymczasowe wyzwalacze tego
/// połączenia. Dzięki nim synchronizacja czyta tylko te rodzaje rekordów,
/// w których coś się ruszyło, zamiast po każdej edycji całą bazę.
const _sources = {
  'client': ['clients'],
  'item': ['items'],
  'quote': ['quotes', 'quote_lines'],
  'protocol': ['protocols'],
  'shopping': ['shopping'],
  'visit': ['visits'],
  'board': ['boards'],
  'photo': ['photos'],
  'company': ['settings'],
  'payment': ['payments'],
  'job': ['jobs'],
  'stock': ['stock_moves'],
  'preset': ['presets', 'settings'],
};

/// Usunięcie zapamiętanego stanu każe sprawdzić rekord od nowa.
const _state = 'sync_state';

final _installed = Expando<bool>();

void _install(Database db) {
  db.execute(
    'CREATE TEMP TABLE IF NOT EXISTS table_versions('
    'name TEXT PRIMARY KEY, n INTEGER NOT NULL)',
  );
  final watched = {
    for (final tables in _sources.values)
      for (final t in tables) t: ['INSERT', 'UPDATE', 'DELETE'],
    _state: ['DELETE'],
  };
  for (final e in watched.entries) {
    db.execute(
      "INSERT OR IGNORE INTO temp.table_versions VALUES('${e.key}', 0)",
    );
    for (final event in e.value) {
      db.execute(
        'CREATE TEMP TRIGGER IF NOT EXISTS version_${e.key}_$event '
        'AFTER $event ON main.${e.key} BEGIN '
        "UPDATE table_versions SET n=n+1 WHERE name='${e.key}'; END",
      );
    }
  }
}

/// Liczba, która rośnie po każdej zmianie mogącej dotyczyć rodzaju [kind].
int kindVersion(Database db, String kind) {
  if (_installed[db] != true) {
    _install(db);
    _installed[db] = true;
  }
  final names = [..._sources[kind]!, _state];
  return db
          .select(
            'SELECT SUM(n) FROM temp.table_versions WHERE name IN '
            '(${names.map((_) => '?').join(',')})',
            names,
          )
          .first
          .values
          .first
      as int;
}
