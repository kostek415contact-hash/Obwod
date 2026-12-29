import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/users/data/access.dart';

const _path = '/api/collections/users/records';
const _groups = '/api/collections/groups/records';

const roleNames = {
  'owner': 'właściciel',
  'worker': 'pracownik',
  'viewer': 'tylko podgląd',
};

/// Grupa uprawnień.
class Group {
  Group({this.id = '', this.name = '', Set<String>? perms})
    : perms = perms ?? {};
  Group.fromRecord(Map<String, dynamic> r)
    : id = r['id'] as String,
      name = r['name'] as String? ?? '',
      perms = decodePerms(r['perms'] as String? ?? '');
  final String id;
  String name;
  Set<String> perms;
}

class User {
  User({
    this.id = '',
    this.email = '',
    this.name = '',
    this.phone = '',
    this.role = 'worker',
    this.canPrices = false,
    this.canDelete = false,
    this.group = '',
    Set<String>? perms,
    this.blocked = false,
  }) : perms = perms ?? {};

  User.fromRecord(Map<String, dynamic> r)
    : id = r['id'] as String,
      email = r['email'] as String? ?? '',
      name = r['name'] as String? ?? '',
      phone = r['phone'] as String? ?? '',
      role = r['role'] as String? ?? '',
      canPrices = r['can_prices'] == true,
      canDelete = r['can_delete'] == true,
      group = r['group'] as String? ?? '',
      blocked = r['blocked'] == true,
      perms = (r['perms'] as String? ?? '').isEmpty
          ? legacyPerms(
              prices: r['can_prices'] == true,
              delete: r['can_delete'] == true,
            )
          : decodePerms(r['perms'] as String);

  final String id;
  String email, name, phone, role, group;
  bool canPrices, canDelete, blocked;

  /// To, co faktycznie wolno: grupa razem ze zmianami dla tej osoby.
  Set<String> perms;

  String get title => name.isEmpty ? email : name;

  String summary(List<Group> groups) {
    final own = groups.where((g) => g.id == group).firstOrNull;
    return [
      if (name.isNotEmpty) email,
      roleNames[role] ?? role,
      if (role == 'worker') own?.name ?? 'bez grupy',
      if (role == 'worker' && own != null && !samePerms(own.perms, perms))
        'ze zmianami',
      if (blocked) 'ZABLOKOWANE',
    ].join(' · ');
  }
}

bool samePerms(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

/// Zmiana grupy u jej członka: to, co miał dodane lub odebrane ponad starą
/// wersję grupy, zostaje.
Set<String> moveToGroup(
  Set<String> own,
  Set<String> before,
  Set<String> after,
) {
  final added = own.difference(before), removed = before.difference(own);
  return after.difference(removed).union(added);
}

/// Konta i grupy na serwerze. Uprawnienia sprawdza serwer.
class UserRepo {
  UserRepo(this.api);
  final Api api;

  Future<List<Map<String, dynamic>>> _list(String path, String sort) async {
    final r = await api.call(
      'GET',
      path,
      query: {'perPage': '200', 'sort': sort},
    );
    return (r['items'] as List).cast<Map<String, dynamic>>();
  }

  Future<List<User>> all() async => [
    for (final u in await _list(_path, 'role')) User.fromRecord(u),
  ];

  Future<List<Group>> groups() async => [
    for (final g in await _list(_groups, 'name')) Group.fromRecord(g),
  ];

  /// Puste [password] przy istniejącym koncie zostawia stare hasło.
  Future<void> save(User u, {String password = ''}) => api.call(
    u.id.isEmpty ? 'POST' : 'PATCH',
    u.id.isEmpty ? _path : '$_path/${u.id}',
    body: {
      if (u.id.isEmpty) 'email': u.email.trim(),
      'name': u.name.trim(),
      'phone': u.phone.trim(),
      'role': u.role,
      'group': u.role == 'worker' ? u.group : '',
      'perms': u.role == 'worker' ? encodePerms(u.perms) : '',
      // starsze wersje programu czytają jeszcze te dwa pola
      'can_prices': u.role == 'worker' && u.perms.contains('item.edit'),
      'can_delete': u.role == 'worker' && u.perms.contains('client.delete'),
      'blocked': u.blocked,
      if (password.isNotEmpty) ...{
        'password': password,
        'passwordConfirm': password,
      },
    },
  );

  Future<void> delete(User u) => api.call('DELETE', '$_path/${u.id}');

  /// Zapisuje grupę i od razu nadaje zmianę jej członkom.
  Future<void> saveGroup(Group g, {Set<String>? before}) async {
    await api.call(
      g.id.isEmpty ? 'POST' : 'PATCH',
      g.id.isEmpty ? _groups : '$_groups/${g.id}',
      body: {'name': g.name.trim(), 'perms': encodePerms(g.perms)},
    );
    if (g.id.isEmpty || before == null) return;
    for (final u in await all()) {
      if (u.group != g.id) continue;
      u.perms = moveToGroup(u.perms, before, g.perms);
      await save(u);
    }
  }

  /// Członkowie zachowują swoje uprawnienia, już bez grupy.
  Future<void> deleteGroup(Group g) async {
    for (final u in await all()) {
      if (u.group != g.id) continue;
      u.group = '';
      await save(u);
    }
    await api.call('DELETE', '$_groups/${g.id}');
  }
}
