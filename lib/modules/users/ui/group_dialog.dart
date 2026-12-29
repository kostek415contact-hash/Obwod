part of 'users_screen.dart';

class _GroupDialog extends StatefulWidget {
  const _GroupDialog(this.repo, this.group, this.users);
  final UserRepo repo;
  final Group group;
  final List<User> users;
  @override
  State<_GroupDialog> createState() => _GroupDialogState();
}

class _GroupDialogState extends State<_GroupDialog> {
  Group get g => widget.group;
  late final name = TextEditingController(text: g.name);
  late Set<String> perms = {...g.perms};
  String error = '';
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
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
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Wpisz nazwę grupy.');
      return;
    }
    run(
      () => widget.repo.saveGroup(
        Group(id: g.id, name: name.text, perms: perms),
        before: g.perms,
      ),
    );
  }

  Future<void> remove() async {
    if (!await confirm(
      context,
      'Usunąć grupę ${g.name}? Osoby zachowają swoje uprawnienia.',
    )) {
      return;
    }
    await run(() => widget.repo.deleteGroup(g));
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.users.where((u) => u.group == g.id && g.id != '');
    return Scaffold(
      appBar: AppBar(title: Text(g.id.isEmpty ? 'Nowa grupa' : g.name)),
      body: Narrow(
        width: 640,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nazwa grupy'),
            ),
            if (members.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'W grupie: ${members.map((u) => u.title).join(', ')}. '
                  'Zmiana od razu ich obejmie.',
                ),
              ),
            const SizedBox(height: 8),
            PermPicker(perms, onChanged: (v) => setState(() => perms = v)),
            if (error.isNotEmpty)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      bottomNavigationBar: ActionBar([
        BarAction('Zapisz', busy ? null : save, accent: true),
        if (g.id.isNotEmpty) BarAction('Usuń grupę', busy ? null : remove),
      ]),
    );
  }
}
