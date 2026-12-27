import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';

/// Zlecenie w kalendarzu. [day] to północ danego dnia, [worker] to e-mail
/// konta pracownika albo pusty napis.
class Job {
  Job({
    String? id,
    this.clientId,
    this.title = '',
    required this.day,
    this.time = '',
    this.worker = '',
    this.note = '',
    this.done = false,
  }) : id = id ?? newId();
  final String id;
  String? clientId;
  String title, time, worker, note;
  int day;
  bool done;
}

/// Początek dnia w milisekundach.
int dayStart(DateTime d) =>
    DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;

/// „8”, „8:30” albo „08.30” jako „08:30”; null, gdy to nie godzina.
String? parseTime(String text) {
  final t = text.trim();
  if (t.isEmpty) return '';
  final m = RegExp(r'^(\d\d?)([:.](\d\d))?$').firstMatch(t);
  if (m == null) return null;
  final h = int.parse(m[1]!), min = int.parse(m[3] ?? '0');
  if (h > 23 || min > 59) return null;
  return '${'$h'.padLeft(2, '0')}:${'$min'.padLeft(2, '0')}';
}

class JobRepo {
  JobRepo(this.db);
  final Database db;

  Job _from(Row r) => Job(
    id: r['id'] as String,
    clientId: r['client_id'] as String?,
    title: r['title'] as String,
    day: r['day'] as int,
    time: r['time'] as String,
    worker: r['worker'] as String,
    note: r['note'] as String,
    done: r['done'] == 1,
  );

  /// Po dniu i godzinie.
  List<Job> all() => db
      .select('SELECT * FROM jobs WHERE deleted=0 ORDER BY day, time, title')
      .map(_from)
      .toList();

  void save(Job j) => db.execute(
    'INSERT OR REPLACE INTO jobs(id,client_id,title,day,time,worker,note,done,updated_at,deleted) '
    'VALUES(?,?,?,?,?,?,?,?,?,0)',
    [
      j.id,
      j.clientId,
      j.title,
      j.day,
      j.time,
      j.worker,
      j.note,
      j.done ? 1 : 0,
      now(),
    ],
  );

  /// Zapis po edycji. Zmiana pracownika to nowy rekord: poprzedni dostaje
  /// usunięcie, bo inaczej zlecenie zostałoby na jego telefonie.
  Job replace(Job j, {required String previousWorker}) {
    if (previousWorker == j.worker) {
      save(j);
      return j;
    }
    // usunięty rekord zachowuje poprzedniego pracownika
    delete(j.id);
    final moved = Job(
      clientId: j.clientId,
      title: j.title,
      day: j.day,
      time: j.time,
      worker: j.worker,
      note: j.note,
      done: j.done,
    );
    save(moved);
    return moved;
  }

  void delete(String id) => db.execute(
    'UPDATE jobs SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
