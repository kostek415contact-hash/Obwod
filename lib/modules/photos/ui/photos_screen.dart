import 'dart:io';

import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/photos/ui/add_photos.dart';
import 'package:obwod/modules/photos/ui/photo_viewer.dart';

const _rooms = [
  'Salon',
  'Kuchnia',
  'Łazienka',
  'Sypialnia',
  'Pokój',
  'Korytarz',
  'Garaż',
  'Rozdzielnica',
];

Future<void> openPhotos(BuildContext context, AppData app, Client client) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => PhotosScreen(app, client)),
    );

class PhotosScreen extends StatefulWidget {
  const PhotosScreen(this.app, this.client, {super.key});
  final AppData app;
  final Client client;
  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  PhotoRepo get repo => widget.app.photos;

  Future<String?> askRoom() async {
    final custom = TextEditingController();
    final rooms = {
      for (final ph in repo.ofClient(widget.client.id))
        if (ph.room.isNotEmpty) ph.room,
      ..._rooms,
    };
    final room = await showSheet<String>(
      context,
      (c) => SheetFrame(
        title: 'Pomieszczenie',
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Anuluj'),
          ),
          mainButton(c, 'Dalej', () => Navigator.pop(c, custom.text.trim())),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in rooms)
                  ActionChip(
                    label: Text(r),
                    onPressed: () => Navigator.pop(c, r),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: custom,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Inne'),
              onSubmitted: (v) => Navigator.pop(c, v.trim()),
            ),
          ],
        ),
      ),
    );
    return room;
  }

  Future<void> add({required bool camera}) async {
    final room = await askRoom();
    if (room == null || !mounted) return;
    await addPhotos(
      context,
      widget.app,
      widget.client.id,
      room,
      camera: camera,
      onAdded: () {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final byRoom = <String, List<Photo>>{};
    for (final ph in repo.ofClient(widget.client.id)) {
      byRoom.putIfAbsent(ph.room, () => []).add(ph);
    }
    return Scaffold(
      appBar: AppBar(title: Text('Zdjęcia: ${widget.client.title}')),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (Platform.isAndroid) ...[
            FloatingActionButton.small(
              heroTag: 'gallery',
              tooltip: 'Z galerii',
              onPressed: () => add(camera: false),
              child: const Icon(Icons.photo_library_outlined),
            ),
            const SizedBox(height: 8),
          ],
          FloatingActionButton.extended(
            heroTag: 'add',
            onPressed: () => add(camera: Platform.isAndroid),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Dodaj zdjęcia'),
          ),
        ],
      ),
      body: byRoom.isEmpty
          ? const Center(child: Text('Brak zdjęć.'))
          : CustomScrollView(
              slivers: [
                for (final room in byRoom.entries) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                      child: Text(
                        '${room.key.isEmpty ? 'Bez pomieszczenia' : room.key} (${room.value.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    sliver: SliverGrid.extent(
                      maxCrossAxisExtent: 160,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      children: [for (final ph in room.value) tile(ph)],
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 140)),
              ],
            ),
    );
  }

  Widget tile(Photo ph) {
    final file = repo.file(ph);
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => PhotoViewer(widget.app, ph)),
        );
        if (mounted) setState(() {});
      },
      child: file.existsSync()
          ? Image.file(
              file,
              fit: BoxFit.cover,
              cacheWidth: 320,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.broken_image_outlined),
            )
          : const Tooltip(
              message: 'Pobierze się przy synchronizacji',
              child: Icon(Icons.cloud_download_outlined),
            ),
    );
  }
}
