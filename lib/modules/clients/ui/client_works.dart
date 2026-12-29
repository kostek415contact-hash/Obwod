import 'package:flutter/material.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/clients/data/visits.dart';
import 'package:obwod/modules/photos/ui/photo_thumbnail.dart';

DateTime dayOf(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return DateTime(d.year, d.month, d.day);
}

/// Dni z opisem pracy lub zdjęciami, od najnowszych.
class ClientWorks extends StatelessWidget {
  const ClientWorks(
    this.app,
    this.clientId, {
    required this.onEdit,
    required this.onChanged,
    super.key,
  });
  final AppData app;
  final String clientId;
  final void Function(Visit) onEdit;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: _days(context),
  );

  /// Dni z opisem pracy lub zdjęciami, od najnowszych.
  List<Widget> _days(BuildContext context) {
    final visits = <DateTime, List<Visit>>{};
    for (final v in app.visits.ofClient(clientId)) {
      visits.putIfAbsent(dayOf(v.day), () => []).add(v);
    }
    final photos = <DateTime, List<Photo>>{};
    for (final ph in app.photos.ofClient(clientId)) {
      photos.putIfAbsent(dayOf(ph.createdAt), () => []).add(ph);
    }
    final days = {...visits.keys, ...photos.keys}.toList()
      ..sort((a, b) => b.compareTo(a));
    if (days.isEmpty)
      return [
        const Padding(
          padding: EdgeInsets.all(4),
          child: Text('Brak opisów i zdjęć.'),
        ),
      ];
    return [
      for (final day in days)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDay(day.millisecondsSinceEpoch),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final v in visits[day] ?? <Visit>[])
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(v.text),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Edytuj opis',
                        onPressed: () => onEdit(v),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Usuń opis',
                        onPressed: () async {
                          if (!await confirm(context, 'Usunąć ten opis?')) {
                            return;
                          }
                          app.visits.delete(v);
                          onChanged();
                        },
                      ),
                    ],
                  ),
                if (photos[day] != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final ph in photos[day]!)
                        PhotoThumbnail(app, ph, onClosed: onChanged),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
    ];
  }
}
