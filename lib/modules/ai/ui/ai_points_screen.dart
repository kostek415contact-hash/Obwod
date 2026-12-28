import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/modules/ai/data/ollama.dart';
import 'package:obwod/modules/ai/data/points.dart';
import 'package:obwod/modules/ai/ui/ai_settings.dart';

/// Opis słowami albo zdjęcie rozdzielnicy → lista obwodów do zatwierdzenia.
/// Zwraca wybrane grupy.
class AiPointsScreen extends StatefulWidget {
  const AiPointsScreen(this.app, {super.key});
  final AppData app;

  @override
  State<AiPointsScreen> createState() => _AiPointsScreenState();
}

class _AiPointsScreenState extends State<AiPointsScreen> {
  final text = TextEditingController();
  List<PointGroup> groups = [];
  final skipped = <PointGroup>{};
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  List<PointGroup> get chosen => [
    for (final g in groups)
      if (!skipped.contains(g)) g,
  ];

  Future<void> run(Future<List<PointGroup>?> Function(Ollama ai) task) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final found = await task(Ollama.of(widget.app));
      if (found != null && mounted) {
        groups = found;
        skipped.clear();
        if (found.isEmpty) error = 'Model nie znalazł żadnego obwodu.';
      }
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> photo(ImageSource source) => run((ai) async {
    final f = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1800,
      maxHeight: 1800,
      imageQuality: 90,
    );
    if (f == null) return null;
    return pointsFromPhoto(ai, await f.readAsBytes());
  });

  @override
  Widget build(BuildContext context) {
    final ready = Ollama.of(widget.app).ready;
    final count = chosen.fold(0, (s, g) => s + g.count);
    return Scaffold(
      appBar: AppBar(title: const Text('Punkty z opisu (AI)')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (!ready) ...[
                const Text('Najpierw połącz z komputerem, na którym jest AI.'),
                const SizedBox(height: 10),
                AiSettings(widget.app),
                TextButton(
                  onPressed: () => setState(() {}),
                  child: const Text('Gotowe'),
                ),
              ] else ...[
                TextField(
                  controller: text,
                  minLines: 3,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Opisz instalację',
                    helperText: 'Możesz dyktować mikrofonem z klawiatury.',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText:
                        'Parter, kuchnia: 4 gniazda B16, płyta B16 3 fazy. '
                        'Jeden RCD 30 mA typ A.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () => run((ai) async {
                              if (text.text.trim().isEmpty) return null;
                              return pointsFromText(ai, text.text.trim());
                            }),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Zrób listę'),
                    ),
                    if (Platform.isAndroid)
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => photo(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Zdjęcie rozdzielnicy'),
                      ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => photo(ImageSource.gallery),
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Zdjęcie z pliku'),
                    ),
                  ],
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Column(
                      children: [
                        LinearProgressIndicator(),
                        SizedBox(height: 6),
                        Text('Model pracuje, to może potrwać minutę lub dwie.'),
                      ],
                    ),
                  ),
              ],
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (groups.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Sprawdź z tym, co widzisz na miejscu. AI może się mylić. '
                    'Odczyty zostają puste.',
                  ),
                ),
                for (final g in groups)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: !skipped.contains(g),
                    title: Text(g.summary),
                    onChanged: (v) => setState(
                      () => v == true ? skipped.remove(g) : skipped.add(g),
                    ),
                  ),
                FilledButton(
                  onPressed: busy || count == 0
                      ? null
                      : () => Navigator.pop(context, chosen),
                  child: Text('Dodaj punkty: $count'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
