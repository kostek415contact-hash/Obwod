import 'dart:io';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';

/// Każdy rekord ma stałe id, datę zmiany i znacznik usunięcia
/// (przygotowanie pod synchronizację).
String newId() {
  final r = Random.secure();
  return List.generate(
    16,
    (_) => r.nextInt(256),
  ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

int now() => DateTime.now().millisecondsSinceEpoch;

/// Kopia bazy bez klucza logowania (może trafić poza urządzenie).
void backupDatabase(Database db, String path) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  if (file.existsSync()) file.deleteSync();
  db.execute('VACUUM INTO ?', [path]);
  final copy = sqlite3.open(path);
  copy.execute("DELETE FROM settings WHERE key='sync.token'");
  copy.execute('VACUUM');
  copy.close();
}

/// Migracje: nowe wersje tylko DOPISUJĄ kolejne wpisy.
const _migrations = <List<String>>[
  [
    'CREATE TABLE clients(id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT NOT NULL, address TEXT NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    'CREATE TABLE items(id TEXT PRIMARY KEY, kind TEXT NOT NULL, name TEXT NOT NULL, unit TEXT NOT NULL, price INTEGER NOT NULL, buy_price INTEGER, code TEXT NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    'CREATE TABLE quotes(id TEXT PRIMARY KEY, client_id TEXT, title TEXT NOT NULL, created_at INTEGER NOT NULL, vat INTEGER NOT NULL, discount_percent INTEGER NOT NULL, discount_amount INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    'CREATE TABLE quote_lines(id TEXT PRIMARY KEY, quote_id TEXT NOT NULL, kind TEXT NOT NULL, name TEXT NOT NULL, unit TEXT NOT NULL, price INTEGER NOT NULL, qty INTEGER NOT NULL, position INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  ],
  [
    'CREATE TABLE sync_state(kind TEXT NOT NULL, rid TEXT NOT NULL, rev INTEGER NOT NULL, pb_id TEXT NOT NULL, doc TEXT NOT NULL, PRIMARY KEY(kind, rid))',
    'CREATE TABLE conflicts(id INTEGER PRIMARY KEY, kind TEXT NOT NULL, rid TEXT NOT NULL, doc TEXT NOT NULL, reason TEXT NOT NULL, at INTEGER NOT NULL)',
  ],
  [
    'CREATE TABLE photos(id TEXT PRIMARY KEY, client_id TEXT NOT NULL, room TEXT NOT NULL, note TEXT NOT NULL, ext TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    'CREATE TABLE photo_uploads(id TEXT PRIMARY KEY)',
    // starsza wersja pomijała nieznane rodzaje: pobierz wszystko jeszcze raz
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
];

Database openDatabase(String? path) {
  final db = path == null ? sqlite3.openInMemory() : sqlite3.open(path);
  final version = db.select('PRAGMA user_version').first.values.first as int;
  if (version > _migrations.length) {
    db.close();
    throw StateError('Baza pochodzi z nowszej wersji programu.');
  }
  for (var v = version; v < _migrations.length; v++) {
    db.execute('BEGIN');
    for (final sql in _migrations[v]) {
      db.execute(sql);
    }
    db.execute('PRAGMA user_version = ${v + 1}');
    db.execute('COMMIT');
  }
  return db;
}
