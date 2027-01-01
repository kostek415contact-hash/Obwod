import 'dart:async';

import 'package:flutter/material.dart';
import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/modules/sync/data/sync_auth.dart';
import 'package:obwod/core/ui/data_list.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/quotes/ui/quote_editor.dart';
import 'package:obwod/modules/sync/ui/sync_screen.dart';
import 'package:obwod/modules/users/data/access.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:obwod/modules/users/ui/perm_picker.dart';

part 'group_dialog.dart';
part 'user_dialog.dart';

/// Konta widzi i zmienia właściciel zalogowany do serwera.
bool managesUsers(AppData app) =>
    app.sync.loggedIn && app.sync.role == 'owner' && app.sync.managesUsers;

typedef _Data = ({List<User> users, List<Group> groups});

class UsersScreen extends StatefulWidget {
  const UsersScreen(this.app, {super.key});
  final AppData app;
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late final repo = UserRepo(widget.app.sync.api);
  late final ready = managesUsers(widget.app) && widget.app.sync.managesPerms;
  late Future<_Data> data = load();
  bool groupsTab = false;

  Future<_Data> load() async => ready
      ? (users: await repo.all(), groups: await repo.groups())
      : (users: <User>[], groups: <Group>[]);

  void reload() => setState(() {
    data = load();
  });

  /// Konta nie idą zwykłą synchronizacją: lista sama pyta serwer.
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (ready && (ModalRoute.of(context)?.isCurrent ?? false)) reload();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> open(Widget dialog) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => dialog),
    );
    if (saved == true && mounted) reload();
  }

  Future<void> addStarters() async {
    try {
      for (final e in starterGroups().entries) {
        await repo.saveGroup(Group(name: e.key, perms: e.value));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    }
    if (mounted) reload();
  }

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pracownicy i uprawnienia')),
    body: !managesUsers(widget.app)
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Kontami zarządza właściciel po zalogowaniu do serwera.',
                    textAlign: TextAlign.center,
                  ),
                  if (!widget.app.sync.loggedIn) ...[
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => LiveView(
                              widget.app.revision,
                              () => SyncScreen(widget.app),
                            ),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      child: const Text('Zaloguj się'),
                    ),
                  ],
                ],
              ),
            ),
          )
        : !ready
        ? _message(
            'Serwer ma starszą wersję bez uprawnień i grup. Zaktualizuj go, '
            'a potem zsynchronizuj program.',
          )
        : FutureBuilder(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _message(describeError(snapshot.error!));
              }
              final d = snapshot.data;
              if (d == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Pracownicy')),
                        ButtonSegment(
                          value: true,
                          label: Text('Grupy uprawnień'),
                        ),
                      ],
                      selected: {groupsTab},
                      onSelectionChanged: (s) =>
                          setState(() => groupsTab = s.first),
                    ),
                  ),
                  Expanded(child: groupsTab ? groupList(d) : userList(d)),
                  ActionBar([
                    groupsTab
                        ? BarAction(
                            'Nowa grupa',
                            () => open(_GroupDialog(repo, Group(), d.users)),
                            accent: true,
                          )
                        : BarAction(
                            'Dodaj pracownika',
                            () => open(_UserDialog(repo, User(), d.groups)),
                            accent: true,
                          ),
                  ]),
                ],
              );
            },
          ),
  );

  Widget userList(_Data d) {
    final columns = [
      column('Pracownik', flex: 2),
      column('Rola i grupa', flex: 3),
    ];
    bool own(User u) => u.email == widget.app.sync.email;
    // własne konto: bez zmian z programu
    VoidCallback? tap(User u) =>
        own(u) ? null : () => open(_UserDialog(repo, u, d.groups));
    Widget end(User u) =>
        own(u) ? const Text('Ty') : const Icon(Icons.chevron_right);
    if (isWide(context)) {
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          TableLine(columns),
          for (final u in d.users)
            TableLine(
              columns,
              onTap: tap(u),
              end: Center(child: end(u)),
              cells: [Text(u.title), Text(u.summary(d.groups))],
            ),
          ...drafts(),
        ],
      );
    }
    return Narrow(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final u in d.users)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(u.blocked ? Icons.block : Icons.person),
                ),
                title: Text(u.title),
                subtitle: Text(u.summary(d.groups)),
                onTap: tap(u),
                trailing: end(u),
              ),
            ),
          ...drafts(),
        ],
      ),
    );
  }

  Widget groupList(_Data d) => Narrow(
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final g in d.groups)
          Card(
            child: ListTile(
              title: Text(g.name),
              subtitle: Text(
                'osób: ${d.users.where((u) => u.group == g.id).length} · '
                '${describePerms(g.perms)}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(_GroupDialog(repo, g, d.users)),
            ),
          ),
        if (d.groups.isEmpty) ...[
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Grupa to zestaw uprawnień, który nadajesz wielu osobom. Jej '
              'zmiana od razu dotyczy wszystkich członków.',
            ),
          ),
          FilledButton.tonal(
            onPressed: addStarters,
            child: const Text(
              'Dodaj gotowe: Pomiarowiec, Sprawdzający, Monter',
            ),
          ),
        ],
      ],
    ),
  );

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
