import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:obwod/core/version.dart';

/// Telefon: okno udostępniania. Komputer: zapis do Dokumenty/Obwod i otwarcie.
Future<void> deliverFile(
  BuildContext context,
  String name,
  Uint8List bytes,
  String mime,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (Platform.isAndroid) {
      final file = File(p.join((await getTemporaryDirectory()).path, name));
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: mime)]),
      );
      return;
    }
    final dir = Directory(
      p.join((await getApplicationDocumentsDirectory()).path, appFolder),
    );
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes);
    messenger.showSnackBar(SnackBar(content: Text('Zapisano: ${file.path}')));
    if (mime == 'application/pdf') {
      await Process.start(Platform.isWindows ? 'explorer.exe' : 'xdg-open', [
        file.path,
      ], mode: ProcessStartMode.detached);
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Nie udało się zapisać pliku: $e')),
    );
  }
}
