import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'package:obwod/core/util/files.dart';

/// Który protokół tworzyć: true to skrócony, null to rezygnacja.
Future<bool?> askPdfKind(BuildContext context) => showModalBottomSheet<bool>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Pełny protokół'),
            subtitle: const Text(
              'Wszystkie rozdziały: legenda, kryteria, statystyki, spis',
            ),
            onTap: () => Navigator.pop(context, false),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Skrócony protokół'),
            subtitle: const Text(
              'Dane, orzeczenie, wyniki, oględziny i podpisy',
            ),
            onTap: () => Navigator.pop(context, true),
          ),
        ),
      ],
    ),
  ),
);

/// Na komputerze plik zapisuje się i otwiera. Na telefonie najpierw można go
/// obejrzeć, a dopiero potem wysłać.
Future<void> showPdf(BuildContext context, String name, Uint8List bytes) async {
  if (!Platform.isAndroid) {
    return deliverFile(context, name, bytes, 'application/pdf');
  }
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.visibility_outlined),
            title: const Text('Podgląd'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final file = File(
                path.join((await getTemporaryDirectory()).path, name),
              );
              await file.writeAsBytes(bytes);
              final result = await OpenFilex.open(
                file.path,
                type: 'application/pdf',
              );
              if (result.type != ResultType.done) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Brak aplikacji do PDF.')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.send_outlined),
            title: const Text('Wyślij lub zapisz'),
            onTap: () => deliverFile(context, name, bytes, 'application/pdf'),
          ),
        ],
      ),
    ),
  );
}
