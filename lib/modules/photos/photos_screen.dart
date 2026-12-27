import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app.dart';
import '../../core/files.dart';
import '../../core/widgets.dart';
import '../clients/clients.dart';
import 'photos.dart';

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

/// Aparat (seria zdjęć) albo wybór plików.
Future<void> addPhotos(
  BuildContext context,
  AppData app,
  String clientId,
  String room, {
  required bool camera,
  VoidCallback? onAdded,
}) async {
  final picker = ImagePicker();
  Future<void> keep(XFile f) async {
    await app.photos.add(clientId, room, f.path);
    onAdded?.call();
  }

  try {
    if (camera) {
      // seria: aparat otwiera się ponownie, aż użytkownik się cofnie
      while (context.mounted) {
        final f = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 2560,
          maxHeight: 2560,
          imageQuality: 85,
        );
        if (f == null) break;
        await keep(f);
      }
    } else {
      for (final f in await picker.pickMultiImage(
        maxWidth: 2560,
        maxHeight: 2560,
        imageQuality: 85,
      )) {
        await keep(f);
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nie udało się dodać zdjęcia: $e')),
      );
    }
  }
}

class PhotoThumbnail extends StatelessWidget {
  const PhotoThumbnail(this.app, this.photo, {super.key, this.onClosed});
  final AppData app;
  final Photo photo;
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) {
    final file = app.photos.file(photo);
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => PhotoViewer(app, photo)),
        );
        onClosed?.call();
      },
      child: SizedBox.square(
        dimension: 88,
        child: file.existsSync()
            ? Image.file(
                file,
                fit: BoxFit.cover,
                cacheWidth: 200,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.broken_image_outlined),
              )
            : const Icon(Icons.cloud_download_outlined),
      ),
    );
  }
}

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
    final room = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Pomieszczenie'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
              TextField(
                controller: custom,
                decoration: const InputDecoration(labelText: 'Inne'),
                onSubmitted: (v) => Navigator.pop(c, v.trim()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, custom.text.trim()),
            child: const Text('Dalej'),
          ),
        ],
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
      appBar: AppBar(title: Text('Zdjęcia: ${widget.client.name}')),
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

class PhotoViewer extends StatefulWidget {
  const PhotoViewer(this.app, this.photo);
  final AppData app;
  final Photo photo;
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  Photo get ph => widget.photo;

  Future<void> edit() async {
    final v = await askFields(context, 'Opis zdjęcia', {
      'Pomieszczenie': ph.room,
      'Opis, np. "przewód 40 cm od narożnika"': ph.note,
    });
    if (v == null || !mounted) return;
    setState(() {
      ph
        ..room = v[0]
        ..note = v[1];
      widget.app.photos.save(ph);
    });
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.app.photos.file(ph);
    final d = DateTime.fromMillisecondsSinceEpoch(ph.createdAt);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${ph.room.isEmpty ? 'Zdjęcie' : ph.room} · ${d.day}.${d.month}.${d.year}',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Opis',
            onPressed: edit,
          ),
          if (file.existsSync())
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Udostępnij lub zapisz',
              onPressed: () async {
                final bytes = await file.readAsBytes();
                if (context.mounted) {
                  await deliverFile(
                    context,
                    ph.fileName,
                    bytes,
                    'image/${ph.ext == 'jpg' ? 'jpeg' : ph.ext}',
                  );
                }
              },
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Usuń',
            onPressed: () async {
              if (!await confirm(context, 'Usunąć to zdjęcie?')) return;
              widget.app.photos.delete(ph);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: file.existsSync()
                ? InteractiveViewer(
                    maxScale: 8,
                    child: Center(child: Image.file(file)),
                  )
                : const Center(child: Text('Plik jeszcze nie został pobrany.')),
          ),
          if (ph.note.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(ph.note),
              ),
            ),
        ],
      ),
    );
  }
}
