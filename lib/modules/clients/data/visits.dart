import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';

/// Opis pracy wykonanej u klienta w danym dniu.
class Visit {
  Visit({String? id, required this.clientId, required this.day, this.text = ''})
    : id = id ?? newId();
  final String id, clientId;
  int day;
  String text;
}

class VisitRepo {
  VisitRepo(this.db);
  final Database db;

  List<Visit> ofClient(String clientId) => db
      .select(
        'SELECT * FROM visits WHERE deleted=0 AND client_id=? ORDER BY day DESC',
        [clientId],
      )
      .map(
        (r) => Visit(
          id: r['id'] as String,
          clientId: r['client_id'] as String,
          day: r['day'] as int,
          text: r['text'] as String,
        ),
      )
      .toList();

  void save(Visit v) => db.execute(
    'INSERT OR REPLACE INTO visits(id,client_id,day,text,updated_at,deleted) VALUES(?,?,?,?,?,0)',
    [v.id, v.clientId, v.day, v.text, now()],
  );

  void delete(Visit v) => db.execute(
    'UPDATE visits SET deleted=1, updated_at=? WHERE id=?',
    [now(), v.id],
  );
}
