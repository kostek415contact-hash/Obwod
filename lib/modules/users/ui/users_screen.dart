import 'package:flutter/material.dart';
import 'package:obwod/core/ui/data_list.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/quotes/ui/quote_editor.dart';
import 'package:obwod/modules/users/data/users.dart';

/// Konta widzi i zmienia właściciel zalogowany do serwera.
bool managesUsers(AppData app) =>
    app.sync.loggedIn && app.sync.role == 'owner' && app.sync.managesUsers;

class UsersScreen extends StatefulWidget {
  const UsersScreen(this.app, {super.key});
  final AppData app;
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late final repo = UserRepo(widget.app.sync.api);
  late Future<List<User>> users = managesUsers(widget.app)
      ? repo.all()
      : Future.value([]);

  void reload() => setState(() {
    users = repo.all();
  });

  Future<void> edit(User u) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _UserDialog(repo, u)),
    );
    if (saved == true && mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pracownicy i uprawnienia')),
    bottomNavigationBar: managesUsers(widget.app)
        ? ActionBar([
            BarAction('Dodaj pracownika', () => edit(User()), accent: true),
          ])
        : null,
    body: !managesUsers(widget.app)
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Kontami zarządza właściciel po zalogowaniu do serwera.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        : FutureBuilder(
            future: users,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text(describeError(snapshot.error!)));
              }
              final list = snapshot.data;
              if (list == null) {
                return const Center(child: CircularProgressIndicator());
              }
              final columns = [
                column('E-mail', flex: 2),
                column('Rola i uprawnienia', flex: 3),
              ];
              if (isWide(context)) {
                return ListView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  children: [
                    TableLine(columns),
                    for (final u in list)
                      TableLine(
                        columns,
                        // własne konto: bez zmian z programu
                        onTap: u.email == widget.app.sync.email
                            ? null
                            : () => edit(u),
                        end: u.email == widget.app.sync.email
                            ? const Center(child: Text('Ty'))
                            : const Icon(Icons.chevron_right),
                        cells: [Text(u.email), Text(u.summary)],
                      ),
                    ...drafts(),
                  ],
                );
              }
              return Narrow(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    const SectionLabel('Konta'),
                    for (final u in list) account(u),
                    ...drafts(),
                  ],
                ),
              );
            },
          ),
  );

  Widget account(User u) {
    final own = u.email == widget.app.sync.email;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: Text(u.email.isEmpty ? '?' : u.email[0].toUpperCase()),
        ),
        title: Text(u.email),
        subtitle: Text(u.summary),
        // własne konto: bez zmian z programu
        onTap: own ? null : () => edit(u),
        trailing: own ? const Text('Ty') : const Icon(Icons.chevron_right),
      ),
    );
  }

  /// Szkice pracowników czekające na właściciela.
  List<Widget> drafts() {
    final list = widget.app.quotes.all().where((q) => q.draft).toList();
    if (list.isEmpty) return [];
    return [
      const SectionLabel('Czeka na Ciebie'),
      for (final q in list)
        Card(
          child: ListTile(
            title: Text(
              [
                widget.app.clients.byId(q.clientId)?.name ?? 'Bez klienta',
                q.title,
              ].where((s) => s.isNotEmpty).join(' · '),
            ),
            subtitle: Text('szkic wyceny: ${formatMoney(q.gross)} brutto'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => QuoteEditor(widget.app, q),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
        ),
    ];
  }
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

  Future<void> remove() async {
    if (!await confirm(context, 'Usunąć konto ${u.email}?')) return;
    setState(() => busy = true);
    try {
      await widget.repo.delete(u);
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(u.id.isEmpty ? 'Nowe konto' : u.email)),
    body: Narrow(
      width: 560,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (u.id.isEmpty) ...[
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'E-mail'),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: password,
            obscureText: true,
            decoration: InputDecoration(
              labelText: u.id.isEmpty
                  ? 'Hasło'
                  : 'Nowe hasło (puste = bez zmian)',
            ),
          ),
          const SectionLabel('Rola'),
          Wrap(
            spacing: 8,
            children: [
              for (final r in roleNames.entries)
                ChoiceChip(
                  label: Text(r.value),
                  selected: role == r.key,
                  onSelected: (_) => setState(() => role = r.key),
                ),
            ],
          ),
          if (role == 'worker') ...[
            const SectionLabel('Może'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Może zmieniać cennik'),
                    value: canPrices,
                    onChanged: (v) => setState(() => canPrices = v),
                  ),
                  SwitchListTile(
                    title: const Text('Może usuwać'),
                    value: canDelete,
                    onChanged: (v) => setState(() => canDelete = v),
                  ),
                ],
              ),
            ),
          ],
          const SectionLabel('Zawsze tak'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(switch (role) {
                'owner' => 'Wszystko, także zarządzanie kontami.',
                'worker' =>
                  'Dodaje i zmienia klientów i wyceny. Widzi tylko swoje '
                      'zlecenia. Jego wycena to szkic bez rabatu, który '
                      'zatwierdza właściciel. Nie widzi płatności i zysku.',
                _ => 'Tylko ogląda.',
              }),
            ),
          ),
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
    bottomNavigationBar: ActionBar([
      BarAction('Zapisz', busy ? null : save, accent: true),
      if (u.id.isNotEmpty) BarAction('Usuń konto', busy ? null : remove),
    ]),
  );
}
