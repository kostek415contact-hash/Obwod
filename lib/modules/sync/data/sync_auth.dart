import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/sync_base.dart';

/// Najkrótsze nowe hasło; serwer pilnuje tego samego.
const minPassword = 15;

/// Konto na serwerze: zakładanie, logowanie i wylogowanie.
mixin SyncAuth on SyncBase {
  /// Zakłada pierwsze konto na pustym serwerze i od razu się loguje.
  Future<void> createOwner(
    String address,
    String email,
    String password,
  ) async {
    try {
      await Api(normalizeServer(address)).call(
        'POST',
        '$usersPath/records',
        body: {
          'email': email.trim(),
          'password': password,
          'passwordConfirm': password,
          'role': 'owner',
        },
      );
    } on ApiException catch (e) {
      if (e.status != 400 && e.status != 403) rethrow;
      throw const FormatException(
        'Konto nie powstało. Jeśli na serwerze są już konta, zaloguj się. '
        'Jeśli to nowy serwer, sprawdź e-mail i czy serwer ma już '
        'aktualizację.',
      );
    }
    await login(address, email, password);
  }

  Future<void> login(String address, String identity, String password) async {
    final url = normalizeServer(address);
    final r = await Api(url).call(
      'POST',
      '$usersPath/auth-with-password',
      body: {'identity': identity.trim(), 'password': password},
    );
    final user = r['record'] as Map<String, dynamic>;
    final account = '$url ${user['id']}';
    if (settings.get('sync.account') != account) {
      // inny serwer lub użytkownik: poprzedni stan synchronizacji nie pasuje
      db.execute('DELETE FROM sync_state');
      db.execute('DELETE FROM changes');
      db.execute('DELETE FROM photo_uploads');
      settings.set('crdt.joined', '');
      settings.set('sync.cursor', '');
      settings.set('sync.account', account);
      settings.set('sync.epoch', '');
      settings.set('sync.restored', '');
    }
    settings.set('sync.server', url);
    settings.set('sync.email', identity.trim());
    remember(r);
  }

  void remember(Map<String, dynamic> auth) {
    final record = auth['record'] as Map<String, dynamic>;
    _noteRestore(record);
    settings.set('sync.users', record.containsKey('can_prices') ? '1' : '0');
    token = auth['token'] as String;
    String flag(String key) => record[key] == true ? '1' : '0';
    final next = {
      'sync.role': record['role'] as String? ?? '',
      'sync.perms': record['perms'] as String? ?? '',
      'sync.canPrices': flag('can_prices'),
      'sync.canDelete': flag('can_delete'),
    };
    // po zmianie uprawnień pobieramy wszystko od nowa: starsze rekordy, które
    // dopiero teraz widać, inaczej nigdy by nie przyszły
    if (next.entries.any((e) => settings.get(e.key) != e.value)) {
      settings.set('sync.cursor', '');
    }
    next.forEach(settings.set);
    settings.set('sync.name', record['name'] as String? ?? '');
    settings.set(
      'sync.permsSupported',
      record.containsKey('perms') ? '1' : '0',
    );
  }

  /// Serwer przywrócono z kopii: patrz [resend].
  void _noteRestore(Map<String, dynamic> record) {
    if (!record.containsKey('epoch')) return;
    final epoch = record['epoch'] as String? ?? '';
    if (epoch == settings.get('sync.epoch')) return;
    settings.set('sync.epoch', epoch);
    // „w-…”: właściciel wyczyścił serwer. Urządzenie, które już z nim
    // synchronizowało, czyści się tak samo, zamiast odsyłać stare dane.
    if (epoch.startsWith('w-') && settings.get('crdt.joined') == '1') {
      wipeData(db, directory);
    } else {
      resend();
    }
  }

  /// Serwer cofnął się w czasie: pobieramy wszystko od nowa i jeszcze raz
  /// wysyłamy swoje zmiany i zdjęcia. Cudzych serwer nie przyjmie (sprawdza
  /// autora), więc każdy dosyła tylko własne.
  void resend() {
    db.execute('UPDATE changes SET sent=0 WHERE author=?', [
      settings.get('sync.email'),
    ]);
    db.execute('DELETE FROM photo_uploads');
    settings.set('sync.cursor', '');
  }

  void logout() => token = '';

  /// Zmiana własnego hasła. Serwer unieważnia wszystkie logowania tej osoby,
  /// więc to urządzenie loguje się od razu od nowa.
  Future<void> changePassword(String old, String password) async {
    await api.call(
      'PATCH',
      '$usersPath/records/$userId',
      body: {
        'oldPassword': old,
        'password': password,
        'passwordConfirm': password,
      },
    );
    await login(server, email, password);
  }
}
