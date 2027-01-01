import 'package:obwod/core/data/cache.dart';

import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/settings/data/settings.dart';

/// Rekord w postaci wysyłanej na serwer. Wycena zawiera swoje pozycje,
/// dzięki czemu zmienia się zawsze w całości.
class Doc {
  Doc(this.data, {this.deleted = false});
  final Map<String, dynamic> data;
  final bool deleted;

  /// Zapis do tabeli stanu synchronizacji.
  late final String encoded = jsonEncode({'data': data, 'deleted': deleted});

  /// Zapis niezależny od kolejności kluczy, do porównań.
  late final String canonical = deleted ? 'deleted' : jsonEncode(_sorted(data));

  static Object? _sorted(Object? v) => switch (v) {
    Map() => {
      for (final k in v.keys.cast<String>().toList()..sort()) k: _sorted(v[k]),
    },
    List() => v.map(_sorted).toList(),
    _ => v,
  };

  bool same(Doc? other) => other != null && other.canonical == canonical;
}

const kinds = [
  'client',
  'item',
  'quote',
  'protocol',
  'shopping',
  'visit',
  'board',
  'photo',
  'company',
  'payment',
  'job',
  'stock',
  'preset',
];

/// Główny pomiarowiec i sprawdzający: po jednym rekordzie na rolę.
const _people = ['inspector', 'supervisor'];
const _personKeys = ['', 'Cert', 'Valid'];

/// Domyślny miernik z „Danych do protokołów”, wysyłany jako jeden rekord.
const _meterId = 'meter-default';
const _meterKeys = [
  'proto.meter',
  'proto.meterSerial',
  'proto.meterCalibration',
];

const _columns = {
  'preset': ('presets', ['type', 'name', 'value']),
  'client': (
    'clients',
    [
      'name',
      'phone',
      'address',
      'email',
      'zip',
      'city',
      'notes',
      'company',
      'nip',
    ],
  ),
  'item': (
    'items',
    ['kind', 'name', 'unit', 'price', 'buy_price', 'code', 'min_qty'],
  ),
  'quote': (
    'quotes',
    [
      'client_id',
      'title',
      'created_at',
      'vat',
      'discount_percent',
      'discount_amount',
      'draft',
      'signature',
      'invoice',
    ],
  ),
  'job': (
    'jobs',
    ['client_id', 'title', 'day', 'time', 'worker', 'note', 'done'],
  ),
  'protocol': ('protocols', ['client_id', 'title', 'created_at', 'data']),
  'visit': ('visits', ['client_id', 'day', 'text']),
  'board': ('boards', ['client_id', 'name', 'created_at', 'data']),
  'stock': (
    'stock_moves',
    ['item_id', 'name', 'unit', 'kind', 'qty', 'client_id', 'note', 'day'],
  ),
  'payment': ('payments', ['quote_id', 'day', 'amount', 'note', 'cost']),
  'shopping': (
    'shopping',
    ['client_id', 'name', 'unit', 'qty', 'done', 'done_at', 'archived'],
  ),
};
const _photo = (
  'photos',
  ['client_id', 'room', 'note', 'ext', 'created_at', 'job_id'],
);
const _optional = {
  'done_at',
  'archived',
  'draft',
  'min_qty',
  'signature',
  'cost',
  'job_id',
  'email',
  'zip',
  'city',
  'notes',
  'company',
  'nip',
  'invoice',
};
const _line = ['id', 'kind', 'name', 'unit', 'price', 'qty', 'buy_price'];

/// Wszystkie lokalne rekordy danego rodzaju, także usunięte.
Map<String, Doc> readDocs(Database db, String kind) => memo(
  db,
  'docs:$kind',
  () {
    // niezmieniony rekord zostaje tym samym obiektem, razem z gotowym
    // zapisem: inaczej każda zmiana kazała kodować całą bazę od nowa
    final last = (_last[db] ??= {})[kind] ?? const <String, Doc>{};
    final docs = _readDocs(db, kind).map((id, doc) {
      final old = last[id];
      return MapEntry(
        id,
        old != null && old.deleted == doc.deleted && _equal(old.data, doc.data)
            ? old
            : doc,
      );
    });
    return _last[db]![kind] = docs;
  },
);

final _last = Expando<Map<String, Map<String, Doc>>>();

/// Czy dane rekordu są takie same, razem z kolejnością kluczy.
bool _equal(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    final other = b.entries.iterator;
    for (final e in a.entries) {
      other.moveNext();
      if (e.key != other.current.key || !_equal(e.value, other.current.value)) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_equal(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

bool _isCompany(String key) =>
    SettingsRepo.fields.containsKey(key) || key == SettingsRepo.logo;

Map<String, Doc> _readDocs(Database db, String kind) {
  if (kind == 'company') {
    return {
      for (final r in db.select('SELECT key,value FROM settings'))
        if (_isCompany(r['key'] as String))
          r['key'] as String: Doc({'value': r['value']}),
    };
  }
  final (table, columns) = kind == 'photo' ? _photo : _columns[kind]!;
  final lines = kind == 'quote'
      ? groupedRows(
          db,
          'SELECT * FROM quote_lines WHERE deleted=0 ORDER BY position',
          'quote_id',
        )
      : const <String, List<Row>>{};
  final settings = SettingsRepo(db);
  return {
    if (kind == 'preset')
      for (final role in _people)
        // pusta osoba idzie tylko po usunięciu, nie ze świeżego urządzenia
        if (settings.get('proto.$role').isNotEmpty ||
            settings.get('proto.${role}Gone') == '1')
          '$role-default': Doc({
            'type': 'default',
            for (final k in _personKeys) k: settings.get('proto.$role$k'),
          }),
    // bez numeru seryjnego nie ma czego przenosić na inne urządzenia
    if (kind == 'preset' && settings.get('proto.meterSerial').isNotEmpty)
      _meterId: Doc({
        'type': 'default',
        for (final k in _meterKeys) k: settings.get(k),
      }),
    for (final r in db.select('SELECT * FROM $table'))
      r['id'] as String: Doc({
        for (final c in columns)
          // puste pola dodane później nie mogą udawać zmiany
          if (r[c] != null || !_optional.contains(c)) c: r[c],
        if (kind == 'quote')
          'lines': [
            for (final l in lines[r['id']] ?? const <Row>[])
              {
                for (final c in _line)
                  if (l[c] != null || c != 'buy_price') c: l[c],
              },
          ],
      }, deleted: r['deleted'] == 1),
  };
}

/// Zapisuje rekord z serwera. Dane o złym kształcie rzucają wyjątek.
void writeDoc(Database db, String kind, String id, Doc doc) {
  final d = doc.data;
  if (kind == 'company') {
    if (!_isCompany(id)) return;
    SettingsRepo(db).set(id, doc.deleted ? '' : d['value'] as String);
    return;
  }
  for (final role in _people) {
    if (kind != 'preset' || id != '$role-default') continue;
    if (doc.deleted) return;
    final values = [for (final k in _personKeys) d[k] as String];
    final settings = SettingsRepo(db);
    for (var i = 0; i < values.length; i++) {
      settings.set('proto.$role${_personKeys[i]}', values[i]);
    }
    settings.set('proto.${role}Gone', values.first.isEmpty ? '1' : '');
    return;
  }
  if (kind == 'preset' && id == _meterId) {
    if (doc.deleted) return;
    final values = [for (final k in _meterKeys) d[k] as String];
    for (var i = 0; i < values.length; i++) {
      SettingsRepo(db).set(_meterKeys[i], values[i]);
    }
    return;
  }
  final (table, columns) = kind == 'photo' ? _photo : _columns[kind]!;
  if (doc.deleted) {
    db.execute('UPDATE $table SET deleted=1, updated_at=? WHERE id=?', [
      now(),
      id,
    ]);
    return;
  }
  // sprawdzenie typów przed zapisem
  if (kind == 'photo' && !safePhoto(id, d['ext'] as String)) {
    throw const FormatException('photo');
  }
  if (kind == 'photo') (d['job_id'] as String?,);
  if (kind == 'preset') {
    (d['name'] as String,);
    if (!['set', 'meter', 'person'].contains(d['type'])) {
      throw const FormatException('preset');
    }
    final value = jsonDecode(d['value'] as String) as List;
    if (d['type'] == 'set') {
      for (final c in value) {
        Circuit.fromJson(c as Map<String, dynamic>);
      }
    }
  }
  if (kind == 'client') {
    (d['name'] as String, d['phone'] as String, d['address'] as String);
    (d['email'] as String?, d['zip'] as String?, d['city'] as String?);
    (d['notes'] as String?, d['company'] as int?, d['nip'] as String?);
  }
  if (kind == 'item') {
    (d['name'] as String, d['price'] as int, d['min_qty'] as int?);
    if (!['labor', 'material'].contains(d['kind'])) {
      throw const FormatException('item');
    }
  }
  if (kind == 'shopping') {
    (d['done_at'] as int?, d['archived'] as int?);
    (
      d['name'] as String,
      d['unit'] as String,
      d['qty'] as int,
      d['done'] as int,
    );
  }
  if (kind == 'visit') {
    (d['client_id'] as String, d['day'] as int, d['text'] as String);
  }
  if (kind == 'job') {
    (
      d['client_id'] as String?,
      d['title'] as String,
      d['day'] as int,
      d['time'] as String,
      d['worker'] as String,
      d['note'] as String,
      d['done'] as int,
    );
  }
  if (kind == 'quote') {
    (d['draft'] as int?, d['signature'] as String?, d['invoice'] as String?);
  }
  if (kind == 'stock') {
    (
      d['item_id'] as String,
      d['name'] as String,
      d['unit'] as String,
      d['qty'] as int,
      d['client_id'] as String?,
      d['note'] as String,
      d['day'] as int,
    );
    if (!['receive', 'issue', 'reserve'].contains(d['kind'])) {
      throw const FormatException('stock');
    }
  }
  if (kind == 'payment') {
    (
      d['quote_id'] as String,
      d['day'] as int,
      d['amount'] as int,
      d['note'] as String,
      d['cost'] as int?,
    );
  }
  if (kind == 'board') {
    final data = jsonDecode(d['data'] as String) as Map<String, dynamic>;
    (data['rows'] as num, d['client_id'] as String, d['name'] as String);
    for (final x in data['devices'] as List) {
      Device.fromJson(x as Map<String, dynamic>);
    }
    (d['created_at'] as int,);
  }
  if (kind == 'protocol') {
    // uszkodzony zapis obwodów nie może wejść do bazy
    final data = jsonDecode(d['data'] as String) as Map<String, dynamic>;
    for (final c in data['circuits'] as List) {
      Circuit.fromJson(c as Map<String, dynamic>);
    }
    (d['title'] as String, d['created_at'] as int);
  }
  db.execute(
    'INSERT OR REPLACE INTO $table(id,${columns.join(',')},updated_at,deleted) '
    'VALUES(?,${'?,' * columns.length}?,0)',
    [id, for (final c in columns) d[c], now()],
  );
  if (kind == 'quote') {
    db.execute('DELETE FROM quote_lines WHERE quote_id=?', [id]);
    final lines = (d['lines'] as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (!['labor', 'material'].contains(l['kind'])) {
        throw const FormatException('line');
      }
      db.execute(
        'INSERT OR REPLACE INTO quote_lines(${_line.join(',')},quote_id,position,updated_at,deleted) '
        'VALUES(?,?,?,?,?,?,?,?,?,?,0)',
        [for (final c in _line) l[c], id, i, now()],
      );
    }
  }
}
