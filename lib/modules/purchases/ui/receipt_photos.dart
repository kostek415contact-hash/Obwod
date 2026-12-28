import 'dart:io';

import 'package:flutter/material.dart';

/// Miniatury skanowanych dokumentów; dotknięcie otwiera zdjęcie z powiększaniem.
class ReceiptPhotos extends StatelessWidget {
  const ReceiptPhotos(this.paths, {super.key});
  final List<String> paths;

  void open(BuildContext context, String path) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Skanowany dokument')),
        body: InteractiveViewer(
          maxScale: 8,
          child: Center(child: Image.file(File(path))),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final path in paths)
        Semantics(
          button: true,
          label: 'Pokaż zdjęcie dokumentu',
          child: InkWell(
            onTap: () => open(context, path),
            child: Image.file(
              File(path),
              width: 90,
              height: 120,
              fit: BoxFit.cover,
              cacheWidth: 270,
              errorBuilder: (_, _, _) => const Icon(Icons.receipt_long),
            ),
          ),
        ),
      const Text('Dotknij, żeby powiększyć'),
    ],
  );
}
