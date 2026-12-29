import 'dart:io';

import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/photos/ui/add_photos.dart';
import 'package:obwod/modules/photos/ui/photo_thumbnail.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';
import 'package:obwod/modules/protocols/ui/sketch.dart';

/// Zdjęcia protokołu w jego kolejności; usunięte z galerii są pomijane.
List<Photo> protocolPhotos(AppData app, Protocol p, [List<String>? ids]) {
  ids ??= p.pictures;
  if (ids.isEmpty) return const [];
  final all = {for (final ph in app.photos.all()) ph.id: ph};
  return [for (final id in ids) ?all[id]];
}

/// Aparat, plik albo rysunek dodawany do protokołu w miejscu [place].
class PictureButtons extends StatelessWidget {
  const PictureButtons(
    this.app,
    this.p, {
    required this.change,
    this.place = '',
    this.attachment = false,
    super.key,
  });
  final bool attachment;
  List<String> get list => attachment ? p.attachments : p.pictures;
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
        change(() => list.add(photo.id));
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
      if (!attachment)
        OutlinedButton.icon(
          onPressed: () => sketch(context),
          icon: const Icon(Icons.draw_outlined),
          label: const Text('Rysunek'),
        ),
    ],
  );
}

/// Zakładka „Zdjęcia”: kolejność na liście to kolejność w PDF.
class PicturesTab extends StatefulWidget {
  const PicturesTab(this.app, this.p, {required this.change, super.key});
  final AppData app;
  final Protocol p;
  final void Function(VoidCallback) change;

  @override
  State<PicturesTab> createState() => _PicturesTabState();
}

class _PicturesTabState extends State<PicturesTab> {
  AppData get app => widget.app;
  Protocol get p => widget.p;
  void change(VoidCallback update) => widget.change(update);

  /// Zdjęcie opisywane w panelu obok siatki.
  String? chosen;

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
    final attached = p.attachments.contains(ph.id);
    if (!await confirm(
      context,
      attached ? 'Usunąć ten załącznik?' : 'Usunąć to zdjęcie?',
    )) {
      return;
    }
    app.photos.delete(ph);
    change(() {
      p.pictures.remove(ph.id);
      p.attachments.remove(ph.id);
    });
  }

  Widget field(
    Photo ph,
    String label,
    String value,
    void Function(String) set,
  ) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextFormField(
      key: ValueKey('$label ${ph.id}'),
      initialValue: value,
      maxLines: null,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => change(() {
        set(v.trim());
        app.photos.save(ph);
      }),
    ),
  );

  /// Siatka miniatur, a obok opis wybranego zdjęcia.
  Widget wide(BuildContext context, List<Photo> photos) {
    final at = photos.indexWhere((ph) => ph.id == chosen);
    final shown = photos.isEmpty ? null : photos[at < 0 ? 0 : at];
    final number = at < 0 ? 0 : at;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              PictureButtons(app, p, change: change),
              const SizedBox(height: 10),
              if (photos.isEmpty)
                const Text(
                  'Dodane zdjęcia i rysunki trafią do PDF po wynikach.',
                ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, ph) in photos.indexed)
                    SizedBox(
                      width: 200,
                      child: Card(
                        key: ValueKey(ph.id),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            width: 2,
                            color: ph == shown
                                ? Theme.of(context).colorScheme.primary
                                : Colors.transparent,
                          ),
                        ),
                        child: InkWell(
                          onTap: () => setState(() => chosen = ph.id),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              children: [
                                PhotoThumbnail(
                                  app,
                                  ph,
                                  onClosed: () => change(() {}),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Fot. ${i + 1}'
                                  '${ph.room.isEmpty ? '' : ' · ${ph.room}'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  ph.note.isEmpty ? 'bez opisu' : ph.note,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              ...attachments(context),
            ],
          ),
        ),
        if (shown != null)
          SizedBox(
            width: 340,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(0, 8, 12, 24),
              child: Section('Opis zdjęcia ${number + 1}', [
                field(
                  shown,
                  'Pomieszczenie',
                  shown.room,
                  (v) => shown.room = v,
                ),
                field(shown, 'Podpis w PDF', shown.note, (v) => shown.note = v),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OutlinedButton(
                      onPressed: number == 0 ? null : () => move(shown, -1),
                      child: const Text('Wyżej'),
                    ),
                    OutlinedButton(
                      onPressed: number == photos.length - 1
                          ? null
                          : () => move(shown, 1),
                      child: const Text('Niżej'),
                    ),
                    OutlinedButton(
                      onPressed: () => remove(context, shown),
                      child: const Text('Usuń'),
                    ),
                  ],
                ),
              ]),
            ),
          ),
      ],
    );
  }

  List<Widget> attachments(BuildContext context) => [
    const Divider(height: 32),
    const Text('Załączniki tylko do tego protokołu'),
    Text(
      'Każdy obraz na osobnej stronie na końcu PDF. Przyjmuje JPG i PNG, '
      'więc schemat z PDF zapisz jako obraz.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 8),
    PictureButtons(app, p, change: change, attachment: true),
    for (final ph in protocolPhotos(app, p, p.attachments))
      ListTile(
        key: ValueKey(ph.id),
        contentPadding: EdgeInsets.zero,
        leading: PhotoThumbnail(app, ph, onClosed: () => change(() {})),
        title: Text(ph.note.isEmpty ? 'Dodaj nazwę załącznika' : ph.note),
        onTap: () => describe(context, ph),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Usuń załącznik',
          onPressed: () => remove(context, ph),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final photos = protocolPhotos(app, p);
    if (MediaQuery.sizeOf(context).width >= railFrom) {
      return wide(context, photos);
    }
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
        ...attachments(context),
      ],
    );
  }
}
