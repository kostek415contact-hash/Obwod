import 'dart:io';

import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/modules/photos/ui/add_photos.dart';
import 'package:obwod/modules/photos/ui/photo_thumbnail.dart';
import 'package:obwod/modules/protocols/ui/diagrams.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/protocols/data/instructions.dart';

/// Instrukcje pomiarów; [open] to rozdział rozwinięty od razu.
class InstructionsScreen extends StatefulWidget {
  const InstructionsScreen(this.app, {this.open = '', super.key});
  final AppData app;
  final String open;

  static void show(BuildContext context, AppData app, [String open = '']) =>
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => InstructionsScreen(app, open: open),
        ),
      );

  @override
  State<InstructionsScreen> createState() => _InstructionsScreenState();
}

class _InstructionsScreenState extends State<InstructionsScreen> {
  /// Własne zdjęcia leżą w galerii bez klienta, więc też się synchronizują.
  Widget photos(String id) {
    final place = 'instr:$id';
    final own = widget.app.photos.all().where(
      (p) => p.clientId.isEmpty && p.room == place,
    );
    Future<void> add({required bool camera}) => addPhotos(
      context,
      widget.app,
      '',
      place,
      camera: camera,
      onAdded: () => setState(() {}),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in own)
            PhotoThumbnail(widget.app, p, onClosed: () => setState(() {})),
          if (Platform.isAndroid)
            OutlinedButton.icon(
              onPressed: () => add(camera: true),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Aparat'),
            ),
          OutlinedButton.icon(
            onPressed: () => add(camera: false),
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Dodaj swoje zdjęcie'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Instrukcje pomiarów')),
    body: Narrow(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final i in instructions)
            Card(
              child: ExpansionTile(
                title: Text(i.title),
                initiallyExpanded: i.id == widget.open,
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MeasurementDiagram(i.id),
                  for (final (n, step) in i.steps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('${n + 1}. $step'),
                    ),
                  if (mistakes[i.id] case final list?) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Częste błędy',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    for (final m in list) Text('• $m'),
                  ],
                  if (i.id != 'start') photos(i.id),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Ściąga do pracy w terenie. Nie zastępuje normy PN-HD 60364-6, '
              'instrukcji miernika ani przepisów BHP.',
            ),
          ),
        ],
      ),
    ),
  );
}
