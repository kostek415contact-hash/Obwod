import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/ui/old_points.dart';

/// Nowy protokół: pusty, z poprzedniego albo z własnego zestawu. Gdy nie ma z
/// czego wybierać, od razu pusty. Null oznacza rezygnację.
///
/// Z karty klienta przychodzi [clientId] i adres [place], a z rozdzielnicy
/// dodatkowo jej obwody [board].
Future<Protocol?> startProtocol(
  BuildContext context,
  AppData app, {
  String? clientId,
  String place = '',
  List<Circuit>? board,
  String boardName = '',
}) async {
  final older = app.protocols.all().any(
    (p) =>
        p.circuits.isNotEmpty && (clientId == null || p.clientId == clientId),
  );
  final hasBoard = board != null && board.isNotEmpty;
  if (!older && pointSets(app).isEmpty) {
    return createProtocol(
      context,
      app,
      hasBoard ? '/' : '',
      clientId: clientId,
      place: place,
      board: board,
    );
  }
  // wartość: '' pusty, null poprzedni, '/' rozdzielnica, inaczej nazwa zestawu
  final choice = await showModalBottomSheet<(String?,)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, redraw) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasBoard)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.electrical_services),
                  title: Text('Z rozdzielnicy „$boardName”'),
                  subtitle: Text('Obwody: ${board.length}'),
                  onTap: () => Navigator.pop(context, ('/',)),
                ),
              ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.note_add_outlined),
                title: const Text('Pusty protokół'),
                onTap: () => Navigator.pop(context, ('',)),
              ),
            ),
            if (older)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('Z poprzedniego protokołu'),
                  subtitle: const Text('Klient, obiekt i punkty bez odczytów'),
                  onTap: () => Navigator.pop(context, (null,)),
                ),
              ),
            for (final e in pointSets(app).entries)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.bookmark_outline),
                  title: Text(e.key),
                  subtitle: Text(
                    'Własny zestaw, punktów: ${e.value.circuits.length}',
                  ),
                  onTap: () => Navigator.pop(context, (e.key,)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Usuń zestaw',
                    onPressed: () async {
                      if (await confirm(context, 'Usunąć zestaw „${e.key}”?')) {
                        removePointSet(app, e.key);
                        if (context.mounted) redraw(() {});
                      }
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return null;
  return createProtocol(
    context,
    app,
    choice.$1,
    clientId: clientId,
    place: place,
    board: board,
  );
}

/// Zakłada protokół od [name]: '' pusty, null z poprzedniego, '/' z
/// rozdzielnicy, inaczej z własnego zestawu.
Future<Protocol?> createProtocol(
  BuildContext context,
  AppData app,
  String? name, {
  String? clientId,
  String place = '',
  List<Circuit>? board,
  String number = '',
}) async {
  Protocol fresh() => blankProtocol(app)
    ..clientId = clientId
    ..place = place;
  final p = fresh();
  if (name == '/') p.circuits.addAll(board ?? const []);
  if (name == '/' || name == '') {
    // nic do przenoszenia
  } else if (name != null) {
    final set = pointSets(app)[name];
    if (set == null) return null;
    p.circuits.addAll(
      copyPoints(set, p, {
        for (final c in set.circuits) placeName(c.level, c.room),
      }),
    );
  } else {
    Protocol? source;
    final points = await Navigator.push<List<Circuit>>(
      context,
      MaterialPageRoute(
        builder: (_) => OldPointsScreen(app, p, onSource: (o) => source = o),
      ),
    );
    final from = source;
    if (points == null || from == null) return null;
    continueFrom(p, from);
    // wybrany klient i jego adres są ważniejsze niż ze starego protokołu
    if (clientId != null) {
      p
        ..clientId = clientId
        ..place = from.clientId == clientId ? from.place : place;
    }
    p.circuits.addAll(points);
  }
  if (number.isNotEmpty) p.number = number;
  app.protocols.save(p);
  return p;
}

/// To, co o obiekcie nie zmienia się między badaniami.
void continueFrom(Protocol p, Protocol from) {
  p
    ..clientId = from.clientId
    ..place = from.place
    ..title = from.title
    ..network = from.network
    ..installation = from.installation
    ..testKind = from.testKind;
}
