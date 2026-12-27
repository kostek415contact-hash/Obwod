import 'package:sqlite3/sqlite3.dart';

/// Pamięć wyników odczytu z bazy. Cały program pisze przez jedno połączenie,
/// więc licznik zmian SQLite wystarcza, żeby wiedzieć, kiedy liczyć od nowa.
///
/// Zapamiętywać tylko to, czego odbiorca nie zmienia (wiersze, sumy, mapy);
/// obiekty do edycji tworzy się z nich za każdym razem od nowa.
T memo<T>(Database db, String key, T Function() compute) {
  // w transakcji wynik może zostać jeszcze wycofany
  if (!db.autocommit) return compute();
  final version = db.select('SELECT total_changes()').first.values.first as int;
  final cache = _cache[db] ??= {};
  if (cache[key] case (final int at, final T value) when at == version) {
    return value;
  }
  final value = compute();
  cache[key] = (version, value);
  return value;
}

final _cache = Expando<Map<String, (int, Object?)>>();

/// Wiersze zapytania pogrupowane po wartości kolumny [column].
Map<String, List<Row>> groupedRows(Database db, String sql, String column) =>
    memo(db, 'grouped:$sql', () {
      final result = <String, List<Row>>{};
      for (final r in db.select(sql)) {
        (result[r[column] as String] ??= []).add(r);
      }
      return result;
    });
