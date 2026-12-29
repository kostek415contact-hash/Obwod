import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/fields.dart';

const _records = '/api/collections/changes/records';

/// Tyle zmian idzie w jednej paczce; serwer ma ten sam limit.
const changeBatch = 50;

const _page = 500;

/// Serwer sprawdza uprawnienia po tym, co już ma, więc od tych pól zależy,
/// czy przyjmie resztę rekordu: idą pierwsze.
int _rank(Change c) {
  final s = segments(c.field);
  return s.length != 1
      ? 3
      : switch (s.single) {
          'draft' => 0,
          'worker' => 1,
          'client_id' => 2,
          _ => 3,
        };
}

/// Wysyłanie i pobieranie zmian z kolekcji „changes”.
class ChangeApi {
  ChangeApi(this.api);
  final Api api;

  /// Powtórzona wysyłka niczego nie dubluje. Zmiany jednego rekordu idą w
  /// jednej paczce, więc serwer przyjmuje je razem albo wcale. Zwraca zmiany
  /// nieprzyjęte (brak uprawnień); błąd sieci rzuca wyjątek.
  Future<List<Change>> push(List<Change> changes) async {
    final records = <(String, String), List<Change>>{};
    for (final c in changes) {
      (records[(c.kind, c.rid)] ??= []).add(c);
    }
    final rejected = <Change>[];
    var batch = <List<Change>>[];
    var size = 0;
    Future<void> flush() async {
      if (batch.isEmpty) return;
      if (!await _batch([for (final g in batch) ...g])) {
        // któryś rekord nie przeszedł: po jednym
        for (final group in batch) {
          if (!await _group(group)) rejected.addAll(group);
        }
      }
      batch = [];
      size = 0;
    }

    for (final list in records.values) {
      // przy tej samej randze zostaje kolejność powstawania
      final group = [
        for (var rank = 0; rank <= 3; rank++)
          ...list.where((c) => _rank(c) == rank),
      ];
      if (size + group.length > changeBatch) await flush();
      if (group.length <= changeBatch) {
        batch.add(group);
        size += group.length;
        continue;
      }
      // rekord większy niż paczka: po kawałku, pierwsza odmowa kończy
      for (var i = 0; i < group.length; i += changeBatch) {
        if (!await _group(group.skip(i).take(changeBatch).toList())) {
          rejected.addAll(group.skip(i));
          break;
        }
      }
    }
    await flush();
    return rejected;
  }

  Future<bool> _batch(List<Change> part) async {
    try {
      await api.call(
        'POST',
        '/api/batch',
        body: {
          'requests': [
            for (final c in part)
              {'method': 'POST', 'url': _records, 'body': c.toJson()},
          ],
        },
      );
      return true;
    } on ApiException catch (e) {
      if (e.status != 400 && e.status != 403) rethrow;
      return false;
    }
  }

  /// Jeden rekord: część mogła już dojść przy przerwanej wysyłce.
  Future<bool> _group(List<Change> group) async {
    if (await _batch(group)) return true;
    final missing = <Change>[];
    for (final c in group) {
      final r = await api.call(
        'GET',
        _records,
        query: {'filter': 'cid=${_quoted(c.cid)}', 'skipTotal': '1'},
      );
      if ((r['items'] as List).isEmpty) missing.add(c);
    }
    if (missing.isEmpty) return true;
    return missing.length < group.length && await _batch(missing);
  }

  /// Numer, pod którym serwer ma zmianę [cid], albo null.
  Future<int?> position(String cid) async {
    final r = await api.call(
      'GET',
      _records,
      query: {'filter': 'cid=${_quoted(cid)}', 'skipTotal': '1'},
    );
    final items = r['items'] as List;
    if (items.isEmpty) return null;
    return ((items.first as Map)['seq'] as num).toInt();
  }

  static String _quoted(String s) => "'${s.replaceAll("'", r"\'")}'";

  /// Zmiany nowsze niż [after] w kolejności nadanej przez serwer i numer
  /// ostatniej z nich.
  Future<({List<Change> changes, int cursor})> pull([int after = 0]) async {
    final changes = <Change>[];
    var cursor = after;
    while (true) {
      final r = await api.call(
        'GET',
        _records,
        query: {
          'filter': 'seq>$cursor',
          'sort': 'seq',
          'perPage': '$_page',
          'skipTotal': '1',
        },
      );
      final items = (r['items'] as List).cast<Map<String, dynamic>>();
      for (final item in items) {
        changes.add(Change.fromJson(item));
        cursor = (item['seq'] as num).toInt();
      }
      if (items.length < _page) return (changes: changes, cursor: cursor);
    }
  }
}
