import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/photos/data/photos.dart';

const _files = '/api/collections/photos/records';

/// Pliki zdjęć: wysłanie nowych i pobranie brakujących.
/// Zwraca (przesłane, nieudane).
Future<(int, int)> syncPhotoFiles(
  Database db,
  String directory,
  Api api,
) async {
  final repo = PhotoRepo(db, directory);
  var done = 0, failed = 0;
  // usunięte na innym urządzeniu
  for (final ph in repo.removed()) {
    if (repo.file(ph).existsSync()) repo.file(ph).deleteSync();
  }
  String? fileToken;
  for (final ph in repo.all()) {
    final file = repo.file(ph);
    final uploaded = db.select('SELECT 1 FROM photo_uploads WHERE id=?', [
      ph.id,
    ]).isNotEmpty;
    final exists = file.existsSync();
    if (exists && uploaded) continue;
    // wysyłamy tylko zdjęcia, których opis serwer przyjął
    final accepted = db.select(
      "SELECT 1 FROM sync_state WHERE kind='photo' AND rid=? AND NOT EXISTS "
      "(SELECT 1 FROM changes WHERE kind='photo' AND rid=? AND sent=0)",
      [ph.id, ph.id],
    ).isNotEmpty;
    if (!accepted) continue;
    try {
      Future<List<Map<String, dynamic>>> remote() async {
        final r = await api.call(
          'GET',
          _files,
          query: {'filter': 'rid="${ph.id}"'},
        );
        return (r['items'] as List).cast<Map<String, dynamic>>();
      }

      if (exists) {
        try {
          await api.upload(_files, {'rid': ph.id}, 'file', ph.fileName, file);
          done++;
        } on ApiException catch (e) {
          // ktoś już wysłał ten plik
          if (e.status != 400 || (await remote()).isEmpty) rethrow;
        }
      } else {
        final found = await remote();
        if (found.isEmpty) continue; // autor jeszcze nie wysłał pliku
        fileToken ??=
            (await api.call('POST', '/api/files/token'))['token'] as String;
        final name = Uri.encodeComponent(found.first['file'] as String);
        final bytes = await api.download(
          '/api/files/photos/${found.first['id']}/$name',
          {'token': fileToken},
        );
        // najpierw plik tymczasowy: przerwane pobieranie nie zostawi urwanego zdjęcia
        await file.parent.create(recursive: true);
        final temp = File('${file.path}.part');
        await temp.writeAsBytes(bytes, flush: true);
        await temp.rename(file.path);
        done++;
      }
      db.execute('INSERT OR IGNORE INTO photo_uploads(id) VALUES(?)', [ph.id]);
    } on ApiException {
      failed++;
    }
  }
  return (done, failed);
}
