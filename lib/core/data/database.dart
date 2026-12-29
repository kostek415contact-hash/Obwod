import 'dart:io';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';

/// Każdy rekord ma stałe id, datę zmiany i znacznik usunięcia
/// (przygotowanie pod synchronizację).
final _random = Random.secure();

String newId() {
  final r = _random;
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

const _restored = [
  'clients',
  'items',
  'quotes',
  'quote_lines',
  'photos',
  'protocols',
  'shopping',
  'visits',
  'boards',
  'payments',
  'jobs',
  'stock_moves',
  'presets',
  'conflicts',
];

/// Usuwa wszystkie dane z urządzenia (po czyszczeniu na serwerze albo na
/// życzenie). Ustawienia programu i logowanie zostają, baza i zdjęcia są
/// najpierw odkładane obok.
void wipeData(Database db, String directory) {
  backupDatabase(db, '$directory/przed-wyczyszczeniem.db');
  final photos = Directory('$directory/photos');
  if (photos.existsSync()) {
    final aside = Directory('$directory/photos-przed-wyczyszczeniem');
    if (aside.existsSync()) aside.deleteSync(recursive: true);
    photos.renameSync(aside.path);
  }
  db.execute('BEGIN');
  try {
    for (final t in [..._restored, 'sync_state', 'changes', 'photo_uploads']) {
      db.execute('DELETE FROM $t');
    }
    db.execute(
      "DELETE FROM settings WHERE key LIKE 'company%' OR key IN "
      "('mine.clients', 'proto.sets', 'proto.meters', 'sync.cursor', "
      "'sync.cursorCid', 'crdt.joined')",
    );
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}

/// Zastępuje dane zawartością kopii. Logowanie zostaje, a stan synchronizacji
/// jest zerowany: przy różnicach wygra serwer, a wersja z kopii trafi do
/// odłożonych zmian, więc stara kopia niczego na serwerze nie nadpisze.
void restoreDatabase(Database db, String backup, String workDirectory) {
  // pracujemy na kopii pliku, oryginału nie ruszamy
  final temp = '$workDirectory/przywracanie.db';
  File(backup).copySync(temp);
  try {
    final check = sqlite3.open(temp);
    final bool ours;
    try {
      ours = check
          .select("SELECT 1 FROM sqlite_master WHERE name='quote_lines'")
          .isNotEmpty;
    } finally {
      check.close();
    }
    if (!ours) throw const FormatException('To nie jest kopia programu Obwód.');
    openDatabase(temp).close(); // starsza kopia dostaje nowe tabele
    backupDatabase(db, '$workDirectory/przed-przywroceniem.db');
    db.execute('ATTACH DATABASE ? AS kopia', [temp]);
    try {
      db.execute('BEGIN');
      for (final t in _restored) {
        db.execute('DELETE FROM main.$t');
        db.execute('INSERT INTO main.$t SELECT * FROM kopia.$t');
      }
      db.execute("DELETE FROM main.settings WHERE key NOT LIKE 'sync.%'");
      db.execute(
        "INSERT INTO main.settings SELECT * FROM kopia.settings WHERE key NOT LIKE 'sync.%'",
      );
      // jak przy pierwszym połączeniu: wygra serwer, różnice z kopii
      // trafią do odłożonych zmian
      db.execute('DELETE FROM main.sync_state');
      db.execute('DELETE FROM main.changes');
      db.execute(
        "DELETE FROM main.settings WHERE key IN ('sync.cursor', 'crdt.joined')",
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    } finally {
      db.execute('DETACH DATABASE kopia');
    }
  } finally {
    final file = File(temp);
    if (file.existsSync()) file.deleteSync();
  }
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
  [
    'CREATE TABLE protocols(id TEXT PRIMARY KEY, client_id TEXT, title TEXT NOT NULL, created_at INTEGER NOT NULL, data TEXT NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'CREATE TABLE shopping(id TEXT PRIMARY KEY, client_id TEXT, name TEXT NOT NULL, unit TEXT NOT NULL, qty INTEGER NOT NULL, done INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'ALTER TABLE shopping ADD COLUMN done_at INTEGER',
    'ALTER TABLE shopping ADD COLUMN archived INTEGER',
    'CREATE TABLE visits(id TEXT PRIMARY KEY, client_id TEXT NOT NULL, day INTEGER NOT NULL, text TEXT NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'CREATE TABLE boards(id TEXT PRIMARY KEY, client_id TEXT NOT NULL, name TEXT NOT NULL, created_at INTEGER NOT NULL, data TEXT NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'CREATE TABLE payments(id TEXT PRIMARY KEY, quote_id TEXT NOT NULL, day INTEGER NOT NULL, amount INTEGER NOT NULL, note TEXT NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'CREATE TABLE jobs(id TEXT PRIMARY KEY, client_id TEXT, title TEXT NOT NULL, day INTEGER NOT NULL, time TEXT NOT NULL, worker TEXT NOT NULL, note TEXT NOT NULL, done INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    'ALTER TABLE quotes ADD COLUMN draft INTEGER',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'CREATE TABLE stock_moves(id TEXT PRIMARY KEY, item_id TEXT NOT NULL, name TEXT NOT NULL, unit TEXT NOT NULL, kind TEXT NOT NULL, qty INTEGER NOT NULL, client_id TEXT, note TEXT NOT NULL, day INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'ALTER TABLE items ADD COLUMN min_qty INTEGER',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'ALTER TABLE quotes ADD COLUMN signature TEXT',
    'ALTER TABLE quote_lines ADD COLUMN buy_price INTEGER',
    'ALTER TABLE payments ADD COLUMN cost INTEGER',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  ['ALTER TABLE photos ADD COLUMN job_id TEXT'],
  [
    'ALTER TABLE clients ADD COLUMN email TEXT',
    'ALTER TABLE clients ADD COLUMN zip TEXT',
    'ALTER TABLE clients ADD COLUMN city TEXT',
    'ALTER TABLE clients ADD COLUMN notes TEXT',
    'ALTER TABLE clients ADD COLUMN company INTEGER',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  [
    'CREATE TABLE presets(id TEXT PRIMARY KEY, type TEXT NOT NULL, name TEXT NOT NULL, value TEXT NOT NULL, updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)',
    "DELETE FROM settings WHERE key='sync.cursor'",
  ],
  // synchronizacja zmianami pól (CRDT); pierwsze połączenie zaczyna od nowa
  [
    'CREATE TABLE changes(cid TEXT PRIMARY KEY, kind TEXT NOT NULL, rid TEXT NOT NULL, field TEXT NOT NULL, value TEXT NOT NULL, hlc TEXT NOT NULL, base TEXT NOT NULL, device TEXT NOT NULL, author TEXT NOT NULL, sent INTEGER NOT NULL DEFAULT 0)',
    'CREATE INDEX changes_record ON changes(kind, rid)',
    'CREATE INDEX changes_waiting ON changes(sent) WHERE sent=0',
    // pole do sprawdzenia albo (puste field) cała odłożona wersja
    "ALTER TABLE conflicts ADD COLUMN field TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE conflicts ADD COLUMN value TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE conflicts ADD COLUMN other TEXT NOT NULL DEFAULT ''",
    'DELETE FROM sync_state',
    "DELETE FROM settings WHERE key IN ('sync.cursor', 'crdt.joined')",
  ],
  // faktury: NIP nabywcy i numer wystawionej faktury
  [
    'ALTER TABLE clients ADD COLUMN nip TEXT',
    'ALTER TABLE quotes ADD COLUMN invoice TEXT',
  ],
];

/// Indeksy nie zmieniają danych, więc nie podnoszą wersji bazy: starszy
/// program i starsze kopie działają z nimi bez zmian.
const _indexes = {
  'quote_lines': 'quote_id',
  'payments': 'quote_id',
  'stock_moves': 'item_id',
  'photos': 'client_id',
  'visits': 'client_id',
  'boards': 'client_id',
};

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
  for (final i in _indexes.entries) {
    db.execute(
      'CREATE INDEX IF NOT EXISTS ${i.key}_${i.value} ON ${i.key}(${i.value})',
    );
  }
  if (path != null) {
    // szybszy zapis i odczyt, który nie czeka na zapis
    db.execute('PRAGMA journal_mode=WAL');
    db.execute('PRAGMA synchronous=NORMAL');
  }
  return db;
}
