import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/database.dart';

const photoTypes = ['jpg', 'jpeg', 'png', 'webp', 'heic'];

/// Nazwa pliku powstaje z id i rozszerzenia, także tych z serwera.
bool safePhoto(String id, String ext) =>
    RegExp(r'^[0-9a-f]{32}$').hasMatch(id) && photoTypes.contains(ext);

class Photo {
  Photo({
    required this.id,
    required this.clientId,
    required this.ext,
    required this.createdAt,
    this.room = '',
    this.note = '',
    this.jobId,
  });
  final String id, ext;
  String clientId;

  /// Zlecenie, przy którym zrobiono zdjęcie.
  String? jobId;
  final int createdAt;
  String room, note;
  String get fileName => '$id.$ext';
}

class PhotoRepo {
  PhotoRepo(this.db, this.directory);
  final Database db;
  final String directory;

  File file(Photo ph) => File(p.join(directory, 'photos', ph.fileName));

  List<Photo> _query(String where, List<Object?> args) => db
      .select(
        'SELECT * FROM photos WHERE $where ORDER BY room, created_at',
        args,
      )
      .where((r) => safePhoto(r['id'] as String, r['ext'] as String))
      .map(
        (r) => Photo(
          id: r['id'] as String,
          clientId: r['client_id'] as String,
          ext: r['ext'] as String,
          createdAt: r['created_at'] as int,
          room: r['room'] as String,
          note: r['note'] as String,
          jobId: r['job_id'] as String?,
        ),
      )
      .toList();

  List<Photo> ofClient(String clientId) =>
      _query('deleted=0 AND client_id=?', [clientId]);
  List<Photo> ofJob(String jobId) => _query('deleted=0 AND job_id=?', [jobId]);
  List<Photo> all() => _query('deleted=0', []);
  List<Photo> removed() => _query('deleted=1', []);

  /// Kopiuje plik do katalogu programu.
  Future<Photo> add(
    String clientId,
    String room,
    String source, {
    String? jobId,
  }) async {
    var ext = p.extension(source).replaceFirst('.', '').toLowerCase();
    if (ext.isEmpty) ext = 'jpg';
    if (!photoTypes.contains(ext)) {
      throw FormatException('Nieobsługiwany format: $ext');
    }
    final photo = Photo(
      id: newId(),
      clientId: clientId,
      ext: ext,
      createdAt: now(),
      room: room,
      jobId: jobId,
    );
    await file(photo).parent.create(recursive: true);
    await File(source).copy(file(photo).path);
    save(photo);
    return photo;
  }

  /// Zapisuje obraz powstały w programie, np. rysunek.
  Future<Photo> addBytes(
    String clientId,
    String room,
    List<int> bytes,
    String ext,
  ) async {
    final photo = Photo(
      id: newId(),
      clientId: clientId,
      ext: ext,
      createdAt: now(),
      room: room,
    );
    await file(photo).parent.create(recursive: true);
    await file(photo).writeAsBytes(bytes);
    save(photo);
    return photo;
  }

  void save(Photo ph) => db.execute(
    'INSERT OR REPLACE INTO photos(id,client_id,room,note,ext,created_at,job_id,updated_at,deleted) VALUES(?,?,?,?,?,?,?,?,0)',
    [
      ph.id,
      ph.clientId,
      ph.room,
      ph.note,
      ph.ext,
      ph.createdAt,
      ph.jobId,
      now(),
    ],
  );

  void delete(Photo ph) {
    db.execute('UPDATE photos SET deleted=1, updated_at=? WHERE id=?', [
      now(),
      ph.id,
    ]);
    if (file(ph).existsSync()) file(ph).deleteSync();
  }
}
