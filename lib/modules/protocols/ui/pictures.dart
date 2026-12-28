import 'dart:io';

import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/photos/ui/add_photos.dart';
import 'package:obwod/modules/photos/ui/photo_thumbnail.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/sketch.dart';

/// Zdjęcia protokołu w jego kolejności; usunięte z galerii są pomijane.
List<Photo> protocolPhotos(AppData app, Protocol p) {
  if (p.pictures.isEmpty) return const [];
  final all = {for (final ph in app.photos.all()) ph.id: ph};
  return [for (final id in p.pictures) ?all[id]];
}

/// Aparat, plik albo rysunek dodawany do protokołu w miejscu [place].
class PictureButtons extends StatelessWidget {
  const PictureButtons(
    this.app,
    this.p, {
    required this.change,
    this.place = '',
    super.key,
  });
  final AppData app;
  final Protocol p;
  final void Function(VoidCallback) change;
  final String place;

  Future<void> add(BuildContext context, {required bool camera}) => addPhotos(
    context,
    app,
    p.clientId ?? '',
    place,
    camera: camera,
    kept: (photo) {
      // PDF przyjmuje tylko JPG i PNG
      if (const ['jpg', 'jpeg', 'png'].contains(photo.ext)) {
        change(() => p.pictures.add(photo.id));
      } else {
        app.photos.delete(photo);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Do protokołu wybierz JPG albo PNG.')),
        );
      }
    },
  );

  Future<void> sketch(BuildContext context) async {
    final png = await Navigator.push<List<int>>(
      context,
      MaterialPageRoute(
        builder: (_) => SketchScreen(
          points: [
            for (final (i, c) in p.ordered.indexed)
              (
                number: i + 1,
                label: c.name.isEmpty ? placeName(c.level, c.room) : c.name,
                color: switch (p.assessCircuit(c).verdict) {
                  Verdict.ok => Colors.green.shade700,
                  Verdict.fail => Colors.red.shade700,
                  Verdict.incomplete => Colors.blueGrey,
                },
              ),
          ],
        ),
      ),
    );
    if (png == null) return;
    final photo = await app.photos.addBytes(
      p.clientId ?? '',
      place,
      png,
      'png',
    );
    change(() => p.pictures.add(photo.id));
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      if (Platform.isAndroid)
        OutlinedButton.icon(
          onPressed: () => add(context, camera: true),
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('Aparat'),
        ),
      OutlinedButton.icon(
        onPressed: () => add(context, camera: false),
        icon: const Icon(Icons.image_outlined),
        label: const Text('Z pliku'),
      ),
      OutlinedButton.icon(
        onPressed: () => sketch(context),
        icon: const Icon(Icons.draw_outlined),
        label: const Text('Rysunek'),
      ),
    ],
  );
}

/// Zakładka „Zdjęcia”: kolejność na liście to kolejność w PDF.
class PicturesTab extends StatelessWidget {
  const PicturesTab(this.app, this.p, {required this.change, super.key});
  final AppData app;
  final Protocol p;
  final void Function(VoidCallback) change;

  Future<void> describe(BuildContext context, Photo ph) async {
    final v = await askFields(context, 'Opis zdjęcia', {
      'Pomieszczenie': ph.room,
      'Opis': ph.note,
    });
    if (v == null) return;
    change(() {
      ph
        ..room = v[0]
        ..note = v[1];
      app.photos.save(ph);
    });
  }

  void move(Photo ph, int step) => change(() {
    final at = p.pictures.indexOf(ph.id);
    final to = (at + step).clamp(0, p.pictures.length - 1);
    p.pictures
      ..removeAt(at)
      ..insert(to, ph.id);
  });

  Future<void> remove(BuildContext context, Photo ph) async {
    if (!await confirm(context, 'Usunąć to zdjęcie?')) return;
    app.photos.delete(ph);
    change(() => p.pictures.remove(ph.id));
  }

  @override
  Widget build(BuildContext context) {
    final photos = protocolPhotos(app, p);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        PictureButtons(app, p, change: change),
        const SizedBox(height: 8),
        if (photos.isEmpty)
          const Text('Dodane zdjęcia i rysunki trafią do PDF po wynikach.'),
        for (final (i, ph) in photos.indexed)
          Card(
            key: ValueKey(ph.id),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  PhotoThumbnail(app, ph, onClosed: () => change(() {})),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: () => describe(context, ph),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Fot. ${i + 1}${ph.room.isEmpty ? '' : ' · ${ph.room}'}',
                          ),
                          Text(
                            ph.note.isEmpty ? 'Dodaj opis' : ph.note,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<VoidCallback>(
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: () => describe(context, ph),
                        child: const Text('Opis'),
                      ),
                      if (i > 0)
                        PopupMenuItem(
                          value: () => move(ph, -1),
                          child: const Text('Wyżej'),
                        ),
                      if (i < photos.length - 1)
                        PopupMenuItem(
                          value: () => move(ph, 1),
                          child: const Text('Niżej'),
                        ),
                      PopupMenuItem(
                        value: () => remove(context, ph),
                        child: const Text('Usuń'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
