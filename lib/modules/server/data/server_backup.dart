import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:obwod/core/version.dart';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Ile kopii zostaje na tym dysku i na drugim (te same liczby co w
/// tools/serwer-kopie.sh).
const _keep = {'dzienne': 7, 'tygodniowe': 4, 'miesieczne': 3};
const _keepSecond = {'dzienne': 14, 'tygodniowe': 8, 'miesieczne': 6};

/// Kopie danych serwera na tym komputerze: `serwer/kopie`, opcjonalnie druga
/// w katalogu wskazanym przez użytkownika.
class ServerBackups {
  ServerBackups(this.serverDirectory);
  final String serverDirectory;

  String get directory => p.join(serverDirectory, 'kopie');
  String get dataDirectory => p.join(serverDirectory, 'pb_data');
  File get _second => File(p.join(serverDirectory, 'druga-kopia'));
  File get _state => File(p.join(directory, 'stan.json'));

  /// Katalog drugiej kopii (inny dysk, pendrive, dysk sieciowy) albo ''.
  String get second =>
      _second.existsSync() ? _second.readAsStringSync().trim() : '';
  set second(String path) {
    if (path.trim().isEmpty) {
      if (_second.existsSync()) _second.deleteSync();
    } else {
      _second.parent.createSync(recursive: true);
      _second.writeAsStringSync(path.trim());
    }
  }

  /// Opisy: `kopia`, `druga`, `proba`.
  Map<String, String> get state {
    try {
      return Map<String, String>.from(
        jsonDecode(_state.readAsStringSync()) as Map,
      );
    } on Exception {
      return {};
    }
  }

  void _note(String key, String value) {
    Directory(directory).createSync(recursive: true);
    _state.writeAsStringSync(jsonEncode({...state, key: value}));
  }

  bool get hasData => File(p.join(dataDirectory, 'data.db')).existsSync();

  /// Wszystkie kopie, najnowsze pierwsze.
  List<File> get files =>
      [for (final kind in _keep.keys) ..._list(p.join(directory, kind))]
        ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));

  /// Czy dziś nie było jeszcze kopii.
  bool due(DateTime now) =>
      hasData && !File(p.join(directory, 'dzienne', _name(now))).existsSync();

  /// Robi kopię, wysyła drugą i raz w tygodniu sprawdza przywracanie.
  Future<void> run([DateTime? at]) async {
    final now = at ?? DateTime.now();
    final target = directory;
    final data = dataDirectory;
    final other = second;
    final file = await Isolate.run(() => _backup(data, target, now));
    _note('kopia', '${_stamp(now)}, ${p.basename(file)}');
    if (other.isEmpty) {
      _note('druga', 'nieustawiona');
    } else {
      try {
        await Isolate.run(() => _send(target, other, now));
        _note('druga', '${_stamp(now)}, wysłana do $other');
      } on FileSystemException {
        _note('druga', '${_stamp(now)}, NIEUDANA: $other jest niedostępny');
      }
    }
    final last = DateTime.tryParse(state['probaDzien'] ?? '');
    if (last == null || now.difference(last).inDays >= 7) await test(now);
  }

  /// Rozpakowuje najnowszą kopię i sprawdza bazę. Zwraca liczbę wpisów.
  Future<int> test([DateTime? at]) async {
    final now = at ?? DateTime.now();
    final newest = _list(p.join(directory, 'dzienne')).lastOrNull;
    if (newest == null) {
      throw const FormatException('Nie ma jeszcze żadnej kopii.');
    }
    final path = newest.path;
    try {
      final records = await Isolate.run(() => _check(path));
      _note(
        'proba',
        '${_stamp(now)}, udana (${p.basename(path)}, wpisów: $records)',
      );
      _note('probaDzien', now.toIso8601String());
      return records;
    } catch (_) {
      _note('proba', '${_stamp(now)}, NIEUDANA (${p.basename(path)})');
      throw FormatException(
        'Kopia ${p.basename(path)} nie daje się przywrócić.',
      );
    }
  }

  /// Zastępuje dane serwera zawartością kopii. Serwer musi być zatrzymany.
  /// Obecne dane nie są kasowane, tylko odkładane obok.
  Future<void> restore(File backup) async {
    final path = backup.path;
    await Isolate.run(() => _check(path));
    final data = Directory(dataDirectory);
    if (data.existsSync()) {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      data.renameSync('$dataDirectory.przed-przywroceniem-$stamp');
    }
    final target = dataDirectory;
    await Isolate.run(() => extractFileToDisk(path, target));
    _markRestored(p.join(target, 'data.db'));
  }
}

/// Urządzenia po tym poznają, że mają przyjąć stan z serwera od nowa.
void _markRestored(String database) {
  final db = sqlite3.open(database);
  try {
    final columns = db.select('PRAGMA table_info(users)');
    if (columns.any((c) => c['name'] == 'epoch')) {
      db.execute('UPDATE users SET epoch = ?', [
        '${DateTime.now().millisecondsSinceEpoch}',
      ]);
    }
  } finally {
    db.close();
  }
}

String _two(int n) => n.toString().padLeft(2, '0');
String _day(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _stamp(DateTime d) => '${_day(d)} ${_two(d.hour)}:${_two(d.minute)}';
String _name(DateTime d) => 'obwod-${_day(d)}.zip';

/// Numer tygodnia od poniedziałku, wystarczy do „jedna kopia na tydzień”.
int _week(DateTime d) =>
    DateTime.utc(
      d.year,
      d.month,
      d.day - (d.weekday - 1),
    ).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

DateTime? _date(File f) {
  final m = RegExp(r'obwod-(\d{4}-\d{2}-\d{2})\.zip$').firstMatch(f.path);
  return m == null ? null : DateTime.parse(m[1]!);
}

/// Kopie w katalogu, od najstarszej.
List<File> _list(String folder) {
  final dir = Directory(folder);
  if (!dir.existsSync()) return [];
  return dir
      .listSync()
      .whereType<File>()
      .where((f) => _date(f) != null)
      .toList()
    ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
}

void _prune(String folder, int keep) {
  final all = _list(folder);
  for (var i = 0; i < all.length - keep; i++) {
    all[i].deleteSync();
  }
}

Future<String> _backup(String data, String target, DateTime now) async {
  final work = Directory.systemTemp.createTempSync('obwod-kopia');
  try {
    final copy = p.join(work.path, 'data.db');
    final db = sqlite3.open(p.join(data, 'data.db'));
    try {
      db.execute('PRAGMA busy_timeout = 20000');
      // spójna kopia także przy działającym serwerze
      db.execute('VACUUM INTO ?', [copy]);
    } finally {
      db.close();
    }
    for (final kind in _keep.keys) {
      Directory(p.join(target, kind)).createSync(recursive: true);
    }
    final file = p.join(target, 'dzienne', _name(now));
    final zip = ZipFileEncoder()..create('$file.tmp');
    await zip.addFile(File(copy), 'data.db');
    final storage = Directory(p.join(data, 'storage'));
    if (storage.existsSync()) await zip.addDirectory(storage);
    await zip.close();
    File('$file.tmp').renameSync(file);
    // pierwsza kopia w tygodniu i w miesiącu zostaje na dłużej
    bool has(String kind, bool Function(DateTime) same) =>
        _list(p.join(target, kind)).any((f) => same(_date(f)!));
    if (!has('tygodniowe', (d) => _week(d) == _week(now))) {
      File(file).copySync(p.join(target, 'tygodniowe', _name(now)));
    }
    if (!has('miesieczne', (d) => d.year == now.year && d.month == now.month)) {
      File(file).copySync(p.join(target, 'miesieczne', _name(now)));
    }
    for (final MapEntry(key: kind, value: keep) in _keep.entries) {
      _prune(p.join(target, kind), keep);
    }
    return file;
  } finally {
    work.deleteSync(recursive: true);
  }
}

void _send(String source, String target, DateTime now) {
  // nie tworzymy katalogu głównego: odłączony dysk ma dać błąd
  if (!Directory(target).existsSync()) {
    throw FileSystemException('brak katalogu', target);
  }
  for (final MapEntry(key: kind, value: keep) in _keepSecond.entries) {
    final newest = _list(p.join(source, kind)).lastOrNull;
    if (newest == null) continue;
    final folder = p.join(target, appFolder.toLowerCase(), kind);
    Directory(folder).createSync(recursive: true);
    newest.copySync(p.join(folder, p.basename(newest.path)));
    _prune(folder, keep);
  }
}

int _check(String archive) {
  final work = Directory.systemTemp.createTempSync('obwod-proba');
  try {
    final input = InputFileStream(archive);
    try {
      final entry = ZipDecoder().decodeStream(input).findFile('data.db');
      if (entry == null) throw const FormatException('Brak bazy w kopii.');
      File(p.join(work.path, 'data.db')).writeAsBytesSync(entry.content);
    } finally {
      input.closeSync();
    }
    final db = sqlite3.open(p.join(work.path, 'data.db'));
    try {
      final ok = db.select('PRAGMA integrity_check').first.values.first;
      if (ok != 'ok') throw const FormatException('Uszkodzona baza.');
      // „records” zostają tylko w kopiach sprzed przejścia na zmiany pól
      final table = db.select(
        "SELECT 1 FROM sqlite_master WHERE name='changes'",
      );
      final name = table.isEmpty ? 'records' : 'changes';
      return db.select('SELECT count(*) FROM $name').first.values.first as int;
    } finally {
      db.close();
    }
  } finally {
    work.deleteSync(recursive: true);
  }
}
