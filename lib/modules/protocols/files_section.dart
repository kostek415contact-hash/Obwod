import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/app.dart';
import '../../core/widgets.dart';
import 'protocol_files.dart';

const _images = XTypeGroup(
  label: 'Zdjęcia',
  extensions: ['jpg', 'jpeg', 'png'],
  mimeTypes: ['image/jpeg', 'image/png'],
);

/// Logo i załączniki protokołów w Ustawieniach.
class ProtocolFilesSection extends StatefulWidget {
  const ProtocolFilesSection(this.app, {super.key});
  final AppData app;
  @override
  State<ProtocolFilesSection> createState() => _ProtocolFilesSectionState();
}

class _ProtocolFilesSectionState extends State<ProtocolFilesSection> {
  late final files = ProtocolFiles(widget.app.directory);

  Future<void> run(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(e is FormatException ? e.message : 'Nie udało się: $e'),
        ),
      );
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Protokoły: logo i załączniki'),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => run(() async {
          final picked = await openFile(acceptedTypeGroups: [_images]);
          if (picked != null) await files.setLogo(await picked.readAsBytes());
        }),
        icon: const Icon(Icons.image_outlined),
        label: Text(files.logo.existsSync() ? 'Zmień logo' : 'Dodaj logo'),
      ),
      OutlinedButton.icon(
        onPressed: () => run(() async {
          for (final f in await openFiles(acceptedTypeGroups: [_images])) {
            await files.add(f.name, await f.readAsBytes());
          }
        }),
        icon: const Icon(Icons.attach_file),
        label: const Text('Dodaj załączniki (uprawnienia, wzorcowanie)'),
      ),
      for (final f in files.list())
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(p.basename(f.path)),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Usuń załącznik',
            onPressed: () async {
              if (await confirm(context, 'Usunąć ${p.basename(f.path)}?')) {
                await run(() => f.delete());
              }
            },
          ),
        ),
      const Text(
        'Te pliki zostają na tym urządzeniu: nie są synchronizowane ani '
        'dołączane do kopii bazy.',
      ),
    ],
  );
}
