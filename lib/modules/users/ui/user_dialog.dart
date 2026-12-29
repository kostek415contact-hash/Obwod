part of 'users_screen.dart';

class _UserDialog extends StatefulWidget {
  const _UserDialog(this.repo, this.user, this.groups);
  final UserRepo repo;
  final User user;
  final List<Group> groups;
  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  User get u => widget.user;
  late final email = TextEditingController(text: u.email);
  late final name = TextEditingController(text: u.name);
  late final phone = TextEditingController(text: u.phone);
  final password = TextEditingController();
  late String role = u.role;
  late String group = u.group;
  // nowe konto zaczyna bez dostępu: nadaje go grupa albo wybór niżej
  late Set<String> perms = {...u.perms};
  late bool blocked = u.blocked;
  String error = '';
  bool busy = false;

  Group? get chosen => widget.groups.where((g) => g.id == group).firstOrNull;

  @override
  void dispose() {
    email.dispose();
    name.dispose();
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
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

  void save() {
    if ((u.id.isEmpty || password.text.isNotEmpty) &&
        password.text.length < minPassword) {
      setState(
        () => error = 'Hasło musi mieć co najmniej $minPassword znaków.',
      );
      return;
    }
    run(
      () => widget.repo.save(
        User(
          id: u.id,
          email: email.text,
          name: name.text,
          phone: phone.text,
          role: role,
          group: chosen == null ? '' : group,
          perms: perms,
          blocked: blocked,
        ),
        password: password.text,
      ),
    );
  }

  Future<void> remove() async {
    if (!await confirm(
      context,
      'Usunąć konto ${u.email}? Aby zachować historię, lepiej je zablokować.',
    )) {
      return;
    }
    await run(() => widget.repo.delete(u));
  }

  @override
  Widget build(BuildContext context) {
    final own = chosen;
    return Scaffold(
      appBar: AppBar(title: Text(u.id.isEmpty ? 'Nowe konto' : u.title)),
      body: Narrow(
        width: 640,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Imię i nazwisko',
                helperText:
                    'Takie jak w „Danych do protokołów”: wpisze się samo '
                    'jako mierzący.',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              inputFormatters: phoneInput,
              decoration: const InputDecoration(labelText: 'Telefon'),
            ),
            const SizedBox(height: 8),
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
            if (role != 'worker')
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  role == 'owner' ? 'Wszystko, także zarządzanie kontami.' : 'Ogląda wszystko poza płatnościami, niczego nie zmienia.',
                ),
              )
            else ...[
              const SectionLabel('Grupa uprawnień'),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('bez grupy'),
                    selected: own == null,
                    onSelected: (_) => setState(() => group = ''),
                  ),
                  for (final g in widget.groups)
                    ChoiceChip(
                      label: Text(g.name),
                      selected: group == g.id,
                      onSelected: (_) => setState(() {
                        group = g.id;
                        perms = {...g.perms};
                      }),
                    ),
                ],
              ),
              const SectionLabel('Uprawnienia tej osoby'),
              if (own != null && !samePerms(own.perms, perms))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => perms = {...own.perms}),
                    child: const Text('Przywróć takie jak w grupie'),
                  ),
                ),
              PermPicker(
                perms,
                base: own?.perms,
                onChanged: (v) => setState(() => perms = v),
              ),
            ],
            if (u.id.isNotEmpty)
              SwitchListTile(
                title: const Text('Konto zablokowane'),
                subtitle: const Text(
                  'Nie zaloguje się i nie zsynchronizuje. Historia zostaje.',
                ),
                value: blocked,
                onChanged: (v) => setState(() => blocked = v),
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
}
