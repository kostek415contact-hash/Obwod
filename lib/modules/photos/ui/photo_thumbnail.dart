import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/photos/ui/photo_viewer.dart';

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
