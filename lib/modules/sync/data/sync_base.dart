import 'package:sqlite3/sqlite3.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/data/secrets.dart';
import 'package:obwod/modules/settings/data/settings.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/users/data/access.dart';

const recordsPath = '/api/collections/records/records';
const usersPath = '/api/collections/users';

/// Wspólne dla części synchronizacji: baza, katalog i zapisane ustawienia.
abstract class SyncBase {
  SyncBase(this.db, this.directory, [Secrets? secrets])
    : settings = SettingsRepo(db),
      secrets = secrets ?? Secrets.none() {
    _moveToken();
  }
  final Database db;
  final Secrets secrets;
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

  String get _key => 'token:$directory';

  /// Klucz logowania: w magazynie systemu, a bez niego w bazie.
  String get token {
    final stored = settings.get('sync.token');
    return stored.isNotEmpty ? stored : secrets.read(_key);
  }

  set token(String value) {
    if (!secrets.available) {
      settings.set('sync.token', value);
      return;
    }
    _wipeToken();
    secrets.write(_key, value).catchError((Object _) {
      settings.set('sync.token', value);
    });
  }

  void _wipeToken() {
    if (settings.get('sync.token').isEmpty) return;
    // nadpisane także w pliku bazy, nie tylko oznaczone jako wolne
    db.execute('PRAGMA secure_delete = ON');
    settings.set('sync.token', '');
  }

  /// Żeton ze starszej wersji programu przenosi się do magazynu kluczy.
  void _moveToken() {
    final old = settings.get('sync.token');
    if (!secrets.available || old.isEmpty) return;
    secrets.write(_key, old).then((_) => _wipeToken(), onError: (Object _) {});
  }

  bool get loggedIn => token.isNotEmpty;

  /// Serwer ma migrację z zarządzaniem kontami.
  bool get managesUsers => settings.get('sync.users') == '1';
  Api get api => Api(server, token);
}
