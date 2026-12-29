import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/photos/data/photos.dart';

/// Aparat (seria zdjęć) albo wybór plików.
Future<void> addPhotos(
  BuildContext context,
  AppData app,
  String clientId,
  String room, {
  required bool camera,
  VoidCallback? onAdded,
  String? jobId,
  ValueChanged<Photo>? kept,
}) async {
  final picker = ImagePicker();
  Future<void> keep(XFile f) async {
    final photo = await app.photos.add(clientId, room, f.path, jobId: jobId);
    kept?.call(photo);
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
