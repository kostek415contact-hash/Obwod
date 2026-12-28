import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/circuit.dart';

class ProtocolRepo {
  ProtocolRepo(this.db);
  final Database db;

  Protocol _from(Row r) {
    final d = jsonDecode(r['data'] as String) as Map<String, dynamic>;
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

  List<Protocol> all() => db
      .select(
        'SELECT * FROM protocols WHERE deleted=0 ORDER BY created_at DESC',
      )
      .map(_from)
      .toList();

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
    for (final p in all().where((p) => p.id == id)) {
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
