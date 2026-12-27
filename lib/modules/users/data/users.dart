import 'package:obwod/modules/sync/data/api.dart';

const _path = '/api/collections/users/records';

const roleNames = {
  'owner': 'właściciel',
  'worker': 'pracownik',
  'viewer': 'tylko podgląd',
};

class User {
  User({
    this.id = '',
    this.email = '',
    this.role = 'worker',
    this.canPrices = false,
    this.canDelete = false,
  });
  User.fromRecord(Map<String, dynamic> r)
    : id = r['id'] as String,
      email = r['email'] as String? ?? '',
      role = r['role'] as String? ?? '',
      canPrices = r['can_prices'] == true,
      canDelete = r['can_delete'] == true;
  final String id;
  String email, role;
  bool canPrices, canDelete;

  String get summary => [
    roleNames[role] ?? role,
    if (role == 'worker' && canPrices) 'cennik',
    if (role == 'worker' && canDelete) 'usuwanie',
  ].join(' · ');
}

/// Konta na serwerze. Uprawnienia sprawdza serwer, nie program.
class UserRepo {
  UserRepo(this.api);
  final Api api;

  Future<List<User>> all() async {
    final r = await api.call(
      'GET',
      _path,
      query: {'perPage': '200', 'sort': 'role'},
    );
    return [
      for (final u in (r['items'] as List).cast<Map<String, dynamic>>())
        User.fromRecord(u),
    ];
  }

  /// Puste [password] przy istniejącym koncie zostawia stare hasło.
  Future<void> save(User u, {String password = ''}) => api.call(
    u.id.isEmpty ? 'POST' : 'PATCH',
    u.id.isEmpty ? _path : '$_path/${u.id}',
    body: {
      if (u.id.isEmpty) 'email': u.email.trim(),
      'role': u.role,
      'can_prices': u.canPrices,
      'can_delete': u.canDelete,
      if (password.isNotEmpty) ...{
        'password': password,
        'passwordConfirm': password,
      },
    },
  );

  Future<void> delete(User u) => api.call('DELETE', '$_path/${u.id}');
}
