import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/sync_base.dart';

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
      db.execute('DELETE FROM photo_uploads');
      settings.set('sync.cursor', '');
      settings.set('sync.account', account);
    }
    settings.set('sync.server', url);
    settings.set('sync.email', identity.trim());
    remember(r);
  }

  void remember(Map<String, dynamic> auth) {
    final record = auth['record'] as Map<String, dynamic>;
    settings.set('sync.users', record.containsKey('can_prices') ? '1' : '0');
    settings.set('sync.token', auth['token'] as String);
    settings.set('sync.role', record['role'] as String? ?? '');
  }

  void logout() => settings.set('sync.token', '');
}
