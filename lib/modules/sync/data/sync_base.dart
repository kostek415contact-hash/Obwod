import 'package:sqlite3/sqlite3.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/settings/data/settings.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/users/data/access.dart';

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
  String get personName => settings.get('sync.name');

  /// Co wolno zalogowanej osobie. Zostaje także po wylogowaniu, bo dane z
  /// serwera nadal są na urządzeniu.
  Access get access => Access(
    role: role,
    perms: settings.get('sync.perms'),
    prices: settings.get('sync.canPrices') == '1',
    delete: settings.get('sync.canDelete') == '1',
  );

  /// Serwer ma migrację z uprawnieniami i grupami.
  bool get managesPerms => settings.get('sync.permsSupported') == '1';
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
