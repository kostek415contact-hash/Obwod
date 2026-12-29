import 'package:flutter/material.dart';
import 'package:obwod/core/ui/data_list.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/databases/data/databases.dart';

/// Tworzenie, włączanie i oznaczanie baz.
class DatabasesScreen extends StatefulWidget {
  const DatabasesScreen(this.databases, {super.key});
  final Databases databases;
  @override
  State<DatabasesScreen> createState() => _DatabasesScreenState();
}

class _DatabasesScreenState extends State<DatabasesScreen> {
  Databases get all => widget.databases;

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> create() async {
    final v = await askFields(
      context,
      'Nowa baza testowa',
      {'Nazwa': 'Testowa', 'Skopiować cennik i dane firmy': 'tak'},
      choices: {
        1: ['tak', 'nie'],
      },
      validate: (v) => v[0].isEmpty ? 'Podaj nazwę.' : null,
    );
    if (v == null || !mounted) return;
    all.create(v[0], copy: v[1] == 'tak');
    setState(() {});
  }

  Future<void> rename(DatabaseEntry e) async {
    final v = await askFields(context, 'Nazwa bazy', {
      'Nazwa': e.name,
    }, validate: (v) => v[0].isEmpty ? 'Podaj nazwę.' : null);
    if (v == null || !mounted) return;
    all.rename(e, v[0]);
    setState(() {});
  }

  void mark(DatabaseEntry e, bool main) {
    if (!main) {
      if (e.id == all.mainId) {
        say('Jedna baza musi być główna. Oznacz tak inną.');
      }
      return;
    }
    final refused = all.setMain(e.id);
    if (refused != null) say(refused);
    setState(() {});
  }

  Widget entry(DatabaseEntry e) {
    final sync = all.open(e.id).sync;
    final on = e.id == all.activeId;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
        child: Column(
          children: [
            ListTile(
              leading: Icon(
                on ? Icons.check_circle : Icons.storage_outlined,
                color: on ? Theme.of(context).colorScheme.primary : null,
              ),
              title: Text(e.name),
              subtitle: Text(
                [
                  if (on) 'włączona',
                  sync.loggedIn ? sync.email : 'bez serwera',
                ].join(' · '),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Zmień nazwę',
                    onPressed: () => rename(e),
                  ),
                  if (all.canRemove(e.id))
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Usuń bazę',
                      onPressed: () async {
                        if (!await confirm(
                          context,
                          'Usunąć bazę „${e.name}” z tego urządzenia razem ze '
                          'zdjęciami i kopiami? Tego nie można cofnąć.',
                        )) {
                          return;
                        }
                        all.remove(e.id);
                        if (mounted) setState(() {});
                      },
                    ),
                ],
              ),
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Główna')),
                    ButtonSegment(value: false, label: Text('Testowa')),
                  ],
                  selected: {e.id == all.mainId},
                  onSelectionChanged: (s) => mark(e, s.first),
                ),
                if (!on)
                  FilledButton(
                    onPressed: () => all.select(e.id),
                    child: const Text('Włącz'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bazy danych')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: create,
      icon: const Icon(Icons.add),
      label: const Text('Nowa baza'),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
      children: [
        const Text(
          'Każda baza ma osobne dane, zdjęcia i logowanie do serwera. '
          'Na tym urządzeniu można mieć ich kilka.',
        ),
        const SizedBox(height: 8),
        if (isWide(context))
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in all.list) SizedBox(width: 460, child: entry(e)),
            ],
          )
        else
          for (final e in all.list) entry(e),
      ],
    ),
  );
}
