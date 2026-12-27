import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/boards/data/board.dart';
import 'package:obwod/modules/boards/data/device.dart';

class BoardRepo {
  BoardRepo(this.db);
  final Database db;

  Board _from(Row r) {
    final d = jsonDecode(r['data'] as String) as Map<String, dynamic>;
    return Board(
      id: r['id'] as String,
      clientId: r['client_id'] as String,
      name: r['name'] as String,
      createdAt: r['created_at'] as int,
      rows: (d['rows'] as num).toInt(),
      devices: [
        for (final x in d['devices'] as List)
          Device.fromJson(x as Map<String, dynamic>),
      ],
    );
  }

  List<Board> ofClient(String clientId) => db
      .select(
        'SELECT * FROM boards WHERE deleted=0 AND client_id=? ORDER BY created_at',
        [clientId],
      )
      .map(_from)
      .toList();

  void save(Board b) => db.execute(
    'INSERT OR REPLACE INTO boards(id,client_id,name,created_at,data,updated_at,deleted) VALUES(?,?,?,?,?,?,0)',
    [
      b.id,
      b.clientId,
      b.name,
      b.createdAt,
      jsonEncode({
        'rows': b.rows,
        'devices': [for (final d in b.devices) d.toJson()],
      }),
      now(),
    ],
  );

  void delete(String id) => db.execute(
    'UPDATE boards SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
