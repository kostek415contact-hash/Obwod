import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/photos/data/photos.dart';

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
