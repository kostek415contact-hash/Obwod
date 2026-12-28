import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Wybór starego protokołu i pomieszczeń, z których przenieść same punkty.
class OldPointsScreen extends StatefulWidget {
  const OldPointsScreen(this.app, this.p, {this.onSource, super.key});

  /// Informuje, z którego protokołu biorą się punkty.
  final void Function(Protocol)? onSource;
  final AppData app;
  final Protocol p;

  @override
  State<OldPointsScreen> createState() => _OldPointsScreenState();
}

class _OldPointsScreenState extends State<OldPointsScreen> {
  /// Najpierw protokoły tego klienta, potem pozostałe.
  late final sources =
      [
        for (final o in widget.app.protocols.all())
          if (o.id != widget.p.id && o.circuits.isNotEmpty) o,
      ]..sort((a, b) {
        int own(Protocol o) =>
            widget.p.clientId != null && o.clientId == widget.p.clientId
            ? 0
            : 1;
        final first = own(a) - own(b);
        return first != 0 ? first : b.createdAt.compareTo(a.createdAt);
      });

  Protocol? from;
  Set<String> places = {};

  void choose(Protocol? o) => setState(() {
    from = o;
    places = {
      for (final c in o?.circuits ?? const <Circuit>[])
        placeName(c.level, c.room),
    };
  });

  String title(Protocol o) =>
      [o.number, o.title].where((s) => s.isNotEmpty).join(' · ');

  String about(Protocol o) => [
    widget.app.clients.byId(o.clientId)?.name ?? '',
    formatDay(o.createdAt),
    'punktów: ${o.circuits.length}',
  ].where((s) => s.isNotEmpty).join(' · ');

  @override
  Widget build(BuildContext context) {
    final source = from;
    final added = source == null
        ? const <Circuit>[]
        : copyPoints(source, widget.p, places);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Punkty ze starego protokołu')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (sources.isEmpty)
                const Text('Nie ma innego protokołu z punktami.')
              else if (source == null)
                for (final o in sources)
                  Card(
                    child: ListTile(
                      title: Text(
                        title(o).isEmpty ? 'Protokół bez numeru' : title(o),
                      ),
                      subtitle: Text(about(o)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => choose(o),
                    ),
                  )
              else ...[
                Card(
                  child: ListTile(
                    title: Text(title(source)),
                    subtitle: Text(about(source)),
                    trailing: TextButton(
                      onPressed: () => choose(null),
                      child: const Text('Inny'),
                    ),
                  ),
                ),
                for (final g in groupCircuits(source.circuits))
                  CheckboxListTile(
                    value: places.contains(placeName(g.floor, g.room)),
                    title: Text(
                      placeName(g.floor, g.room).isEmpty
                          ? 'Bez pomieszczenia'
                          : placeName(g.floor, g.room),
                    ),
                    subtitle: Text('Punktów: ${g.circuits.length}'),
                    onChanged: (v) => setState(() {
                      final name = placeName(g.floor, g.room);
                      v ?? false ? places.add(name) : places.remove(name);
                    }),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Przechodzą nazwy, miejsca, obwody, zabezpieczenia, RCD i '
                  'układ sieci. Odczyty, uwagi, zdjęcia i podpisy zostają '
                  'puste. Punkty, które już są w protokole, są pomijane.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: added.isEmpty
                      ? null
                      : () {
                          widget.onSource?.call(source);
                          Navigator.pop(context, added);
                        },
                  child: Text('Przenieś punkty: ${added.length}'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => deliverFile(
                    context,
                    'punkty-${source.id.substring(0, 6)}.csv',
                    // znacznik BOM: arkusz sam rozpozna polskie litery
                    Uint8List.fromList(
                      utf8.encode('\uFEFF${pointList(source)}'),
                    ),
                    'text/csv',
                  ),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Zapisz listę punktów do pliku'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
