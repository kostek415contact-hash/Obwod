import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/updates/data/updater.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/data/secrets.dart';
import 'package:obwod/modules/settings/data/settings.dart';

class DatabaseEntry {
  DatabaseEntry(this.id, this.name);

  /// Pusty dla pierwszej bazy, która leży wprost w katalogu programu.
  final String id;
  String name;
}

/// Osobne bazy na jednym urządzeniu. Każda ma własne dane, zdjęcia, kopie
/// i logowanie do serwera. Dokładnie jedna jest główna, pozostałe testowe.
class Databases extends ChangeNotifier {
  Databases(this.root, {Secrets? secrets})
    : secrets = secrets ?? Secrets.none() {
    final file = File(p.join(root, 'bazy.json'));
    if (!file.existsSync()) return;
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    list
      ..clear()
      ..addAll([
        for (final e in json['list'] as List)
          DatabaseEntry(e['id'] as String, e['name'] as String),
      ]);
    mainId = json['main'] as String;
    activeId = json['active'] as String;
    if (!list.any((e) => e.id == activeId)) activeId = mainId;
  }

  final String root;
  final Secrets secrets;
  final list = <DatabaseEntry>[DatabaseEntry('', 'Główna')];
  String mainId = '', activeId = '';

  /// Ile razy przełączono bazę od uruchomienia.
  int switches = 0;
  final _open = <String, AppData>{};

  String directory(String id) => id.isEmpty ? root : p.join(root, 'bazy', id);
  DatabaseEntry get active => list.firstWhere((e) => e.id == activeId);
  bool get isTest => activeId != mainId;

  /// Otwarte bazy zostają otwarte: trwająca synchronizacja może dokończyć.
  AppData open(String id) => _open.putIfAbsent(id, () {
    Directory(directory(id)).createSync(recursive: true);
    final data = AppData(
      openDatabase(p.join(directory(id), 'obwod.db')),
      directory(id),
      secrets: secrets,
    )..databases = this;
    noteAppVersion(data.settings);
    return data;
  });

  AppData get current => open(activeId);

  void _save() {
    final file = File(p.join(root, 'bazy.json.nowy'));
    file.writeAsStringSync(
      jsonEncode({
        'active': activeId,
        'main': mainId,
        'list': [
          for (final e in list) {'id': e.id, 'name': e.name},
        ],
      }),
      flush: true,
    );
    file.renameSync(p.join(root, 'bazy.json'));
    notifyListeners();
  }

  /// Nowa baza testowa; [copy] przenosi do niej cennik i dane firmy.
  DatabaseEntry create(String name, {bool copy = false}) {
    final entry = DatabaseEntry(newId().substring(0, 8), name);
    final source = current;
    final target = open(entry.id);
    if (copy) {
      for (final item in source.prices.all()) {
        target.prices.save(item);
      }
      for (final key in SettingsRepo.fields.keys) {
        target.settings.set(key, source.settings.get(key));
      }
    }
    target.settings.set('theme', source.settings.get('theme'));
    list.add(entry);
    _save();
    return entry;
  }

  void rename(DatabaseEntry e, String name) {
    e.name = name;
    _save();
  }

  void select(String id) {
    if (id == activeId) return;
    activeId = id;
    switches++;
    _save();
  }

  /// Nazwa bazy po drugiej stronie podziału (główna i testowa), która używa
  /// tego samego serwera. Wspólny serwer wymieszałby ich dane.
  String? sharedServer(String id, String url, {String? main}) {
    final mainOne = main ?? mainId;
    for (final e in list) {
      if (e.id != id &&
          (e.id == mainOne) != (id == mainOne) &&
          open(e.id).sync.server == url) {
        return e.name;
      }
    }
    return null;
  }

  /// Zwraca powód odmowy albo null po udanej zmianie.
  String? setMain(String id) {
    final url = open(id).sync.server;
    final other = url.isEmpty ? null : sharedServer(id, url, main: id);
    if (other != null) {
      return 'Ta baza i „$other” używają tego samego adresu serwera.';
    }
    mainId = id;
    _save();
    return null;
  }

  /// Pierwszej, głównej i włączonej bazy nie da się usunąć.
  bool canRemove(String id) => id.isNotEmpty && id != mainId && id != activeId;

  void remove(String id) {
    if (!canRemove(id)) return;
    open(id).sync.logout();
    _open.remove(id)?.db.close();
    list.removeWhere((e) => e.id == id);
    _save();
    final folder = Directory(directory(id));
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }

  void close() {
    for (final app in _open.values) {
      app.db.close();
    }
    _open.clear();
  }
}
