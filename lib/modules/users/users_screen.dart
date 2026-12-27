import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/widgets.dart';
import 'users.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen(this.app, {super.key});
  final AppData app;
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late final repo = UserRepo(widget.app.sync.api);
  late Future<List<User>> users = repo.all();

  void reload() => setState(() {
    users = repo.all();
  });

  Future<void> edit(User u) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UserDialog(repo, u),
    );
    if (saved == true && mounted) reload();
  }

  Future<void> remove(User u) async {
    if (!await confirm(context, 'Usunąć konto ${u.email}?')) return;
    try {
      await repo.delete(u);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    }
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pracownicy i uprawnienia')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => edit(User()),
      icon: const Icon(Icons.person_add),
      label: const Text('Dodaj'),
    ),
    body: FutureBuilder(
      future: users,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text(describeError(snapshot.error!)));
        }
        final list = snapshot.data;
        if (list == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            for (final u in list)
              ListTile(
                title: Text(u.email),
                subtitle: Text(u.summary),
                // własne konto: bez zmian z programu
                onTap: u.email == widget.app.sync.email ? null : () => edit(u),
                trailing: u.email == widget.app.sync.email
                    ? const Text('Ty')
                    : IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Usuń konto',
                        onPressed: () => remove(u),
                      ),
              ),
          ],
        );
      },
    ),
  );
}

class _UserDialog extends StatefulWidget {
  const _UserDialog(this.repo, this.user);
  final UserRepo repo;
  final User user;
  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  User get u => widget.user;
  late final email = TextEditingController(text: u.email);
  final password = TextEditingController();
  late String role = u.role;
  late bool canPrices = u.canPrices, canDelete = u.canDelete;
  String error = '';
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if ((u.id.isEmpty || password.text.isNotEmpty) &&
        password.text.length < 8) {
      setState(() => error = 'Hasło musi mieć co najmniej 8 znaków.');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.repo.save(
        User(
          id: u.id,
          email: email.text,
          role: role,
          canPrices: role == 'worker' && canPrices,
          canDelete: role == 'worker' && canDelete,
        ),
        password: password.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(u.id.isEmpty ? 'Nowe konto' : u.email),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (u.id.isEmpty)
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'E-mail'),
            ),
          TextField(
            controller: password,
            obscureText: true,
            decoration: InputDecoration(
              labelText: u.id.isEmpty
                  ? 'Hasło'
                  : 'Nowe hasło (puste = bez zmian)',
            ),
          ),
          const SizedBox(height: 16),
          DropdownButton<String>(
            isExpanded: true,
            value: role,
            items: [
              for (final r in roleNames.entries)
                DropdownMenuItem(value: r.key, child: Text(r.value)),
            ],
            onChanged: (v) => setState(() => role = v!),
          ),
          if (role == 'worker') ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Może zmieniać cennik'),
              value: canPrices,
              onChanged: (v) => setState(() => canPrices = v!),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Może usuwać'),
              value: canDelete,
              onChanged: (v) => setState(() => canDelete = v!),
            ),
          ],
          Text(switch (role) {
            'owner' => 'Wszystko, także zarządzanie kontami.',
            'worker' => 'Dodaje i zmienia klientów i wyceny.',
            _ => 'Tylko ogląda.',
          }),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Anuluj'),
      ),
      FilledButton(onPressed: busy ? null : save, child: const Text('Zapisz')),
    ],
  );
}
