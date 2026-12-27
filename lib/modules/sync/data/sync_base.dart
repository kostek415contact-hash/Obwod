import 'package:sqlite3/sqlite3.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/settings/data/settings.dart';
import 'package:obwod/modules/sync/data/api.dart';

const recordsPath = '/api/collections/records/records';
const usersPath = '/api/collections/users';

/// Wspólne dla części synchronizacji: baza, katalog i zapisane ustawienia.
abstract class SyncBase {
  SyncBase(this.db, this.directory) : settings = SettingsRepo(db);
  final Database db;
  final String directory;
  final SettingsRepo settings;

  String get server => settings.get('sync.server');
  String get email => settings.get('sync.email');
  String get role => settings.get('sync.role');
  bool get isWorker => role == 'worker';
  String get userId => settings.get('sync.account').split(' ').last;

  /// Losowy znak tego urządzenia.
  String get device {
    if (settings.get('sync.device').isEmpty) {
      settings.set('sync.device', newId());
    }
    return settings.get('sync.device');
  }

  bool get loggedIn => settings.get('sync.token').isNotEmpty;

  /// Serwer ma migrację z zarządzaniem kontami.
  bool get managesUsers => settings.get('sync.users') == '1';
  Api get api => Api(server, settings.get('sync.token'));
}
