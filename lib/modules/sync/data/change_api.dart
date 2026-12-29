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

  /// Powtórzona wysyłka niczego nie dubluje. Zwraca zmiany, których serwer
  /// nie przyjął (brak uprawnień); błąd sieci rzuca wyjątek.
  Future<List<Change>> push(List<Change> changes) async {
    // przy tej samej randze zostaje kolejność powstawania
    final order = [
      for (var rank = 0; rank <= 3; rank++)
        ...changes.where((c) => _rank(c) == rank),
    ];
    final rejected = <Change>[];
    for (var i = 0; i < order.length; i += changeBatch) {
      final part = order.skip(i).take(changeBatch).toList();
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
      } on ApiException catch (e) {
        if (e.status != 400 && e.status != 403) rethrow;
        // paczka przechodzi w całości albo wcale: po jednej
        for (final c in part) {
          if (!await _one(c)) rejected.add(c);
        }
      }
    }
    return rejected;
  }

  Future<bool> _one(Change c) async {
    try {
      await api.call('POST', _records, body: c.toJson());
      return true;
    } on ApiException catch (e) {
      if (e.status != 400 && e.status != 403) rethrow;
      final r = await api.call(
        'GET',
        _records,
        query: {'filter': 'cid=${_quoted(c.cid)}', 'skipTotal': '1'},
      );
      return (r['items'] as List).isNotEmpty;
    }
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
