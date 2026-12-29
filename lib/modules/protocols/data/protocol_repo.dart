import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/cache.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/circuit.dart';

class ProtocolRepo {
  ProtocolRepo(this.db);
  final Database db;

  /// Klienci widoczni dla zalogowanej osoby; null to wszyscy.
  Set<String>? Function()? scope;

  bool _visible(String? client, Set<String>? only) =>
      only == null || client == null || only.contains(client);

  /// Odczytany zapis każdego protokołu. Od nowa rozbierany jest tylko ten,
  /// którego treść się zmieniła; rozbiór wszystkich zacinał pisanie. Obiekty
  /// do edycji powstają z tego za każdym razem od nowa, więc nic z zapisanej
  /// mapy nie może do nich trafić bez kopii.
  static final _decoded =
      Expando<Map<String, (String, Map<String, dynamic>)>>();

  Map<String, dynamic> _data(String id, String text) {
    final cache = _decoded[db] ??= {};
    if (cache[id] case (final was, final data) when was == text) return data;
    final data = jsonDecode(text) as Map<String, dynamic>;
    cache[id] = (text, data);
    return data;
  }

  Protocol _from(Row r) {
    final d = _data(r['id'] as String, r['data'] as String);
    String s(String k) => d[k] as String? ?? '';
    return Protocol(
      id: r['id'] as String,
      clientId: r['client_id'] as String?,
      title: r['title'] as String,
      createdAt: r['created_at'] as int,
      number: s('number'),
      testKind: d['testKind'] as String? ?? 'okresowe',
      nextDate: s('nextDate'),
      conditions: s('conditions'),
      supervisor: s('supervisor'),
      norms: d['norms'] as String? ?? defaultNorms,
      installation: d['installation'] as String? ?? 'istniejąca',
      signature: s('signature'),
      extra: {for (final k in protocolTexts) k: s(k)},
      place: s('place'),
      network: s('network'),
      u0: (d['u0'] as num?)?.toDouble() ?? 230,
      strict: d['strict'] as bool? ?? false,
      inspector: s('inspector'),
      meter: s('meter'),
      notes: s('notes'),
      pictures: [
        for (final e in d['pictures'] as List? ?? [])
          (e as Map)['id'] as String,
      ],
      attachments: [
        for (final e in d['attachments'] as List? ?? [])
          (e as Map)['id'] as String,
      ],
      forms: {
        for (final e in (d['forms'] as Map? ?? {}).entries)
          e.key as String: e.value as String,
      },
      circuits: [
        // starsze obwody bez znaku dostają numer: ten sam na każdym urządzeniu
        for (final (i, c) in (d['circuits'] as List? ?? []).indexed)
          Circuit.fromJson(c as Map<String, dynamic>, 'i$i'),
      ],
    );
  }

  static const _select =
      'SELECT id,client_id,title,created_at,data FROM protocols WHERE deleted=0';

  static final _shared = Expando<Map<String, (List<Object?>, Protocol)>>();

  ResultSet _rows() => db.select('$_select ORDER BY created_at DESC');

  /// Świeże obiekty, które wolno zmieniać.
  List<Protocol> all() {
    final only = scope?.call();
    return [
      for (final r in _rows())
        if (_visible(r['client_id'] as String?, only)) _from(r),
    ];
  }

  /// Te same protokoły tylko do czytania: list, przypomnień i porównań.
  /// Obiekt powstaje od nowa dopiero po zmianie jego zapisu, więc nie wolno
  /// go zmieniać ani otwierać w edytorze (do tego jest [byId]).
  /// [everyone] pomija zawężenie widoku: numeracja musi liczyć wszystkie.
  List<Protocol> peek({bool everyone = false}) {
    final only = everyone ? null : scope?.call();
    final cache = _shared[db] ??= {};
    return memo(db, 'protocols', () {
      final result = <Protocol>[];
      for (final r in _rows()) {
        final id = r['id'] as String;
        final row = [r['client_id'], r['title'], r['created_at'], r['data']];
        var hit = cache[id];
        if (hit == null || !_same(hit.$1, row)) {
          hit = cache[id] = (row, _from(r));
        }
        result.add(hit.$2);
      }
      return result;
    }).where((p) => _visible(p.clientId, only)).toList();
  }

  static bool _same(List<Object?> a, List<Object?> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Jeden protokół do edycji.
  Protocol? byId(String id) =>
      db.select('$_select AND id=?', [id]).map(_from).firstOrNull;

  void save(Protocol p) => db.execute(
    'INSERT OR REPLACE INTO protocols(id,client_id,title,created_at,data,updated_at,deleted) '
    'VALUES(?,?,?,?,?,?,0)',
    [
      p.id,
      p.clientId,
      p.title,
      p.createdAt,
      jsonEncode({
        'number': p.number,
        'testKind': p.testKind,
        'nextDate': p.nextDate,
        'conditions': p.conditions,
        'supervisor': p.supervisor,
        'norms': p.norms,
        'installation': p.installation,
        if (p.signature.isNotEmpty) 'signature': p.signature,
        for (final k in protocolTexts) k: p.text(k),
        'place': p.place,
        'network': p.network,
        'u0': p.u0,
        'strict': p.strict,
        'inspector': p.inspector,
        'meter': p.meter,
        'notes': p.notes,
        'circuits': [for (final c in p.circuits) c.toJson()],
        if (p.forms.isNotEmpty) 'forms': p.forms,
        // lista map z id: tak łączy je synchronizacja
        if (p.pictures.isNotEmpty)
          'pictures': [
            for (final id in p.pictures) {'id': id},
          ],
        if (p.attachments.isNotEmpty)
          'attachments': [
            for (final id in p.attachments) {'id': id},
          ],
      }),
      now(),
    ],
  );

  void delete(String id) {
    // zdjęć bez klienta nie widać nigdzie poza protokołem
    if (byId(id) case final p?) {
      for (final picture in [...p.pictures, ...p.attachments]) {
        db.execute(
          "UPDATE photos SET deleted=1, updated_at=? WHERE id=? AND client_id=''",
          [now(), picture],
        );
      }
    }
    db.execute('UPDATE protocols SET deleted=1, updated_at=? WHERE id=?', [
      now(),
      id,
    ]);
  }
}
