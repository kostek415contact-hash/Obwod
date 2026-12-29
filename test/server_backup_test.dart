import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/server/data/server_backup.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;
  late ServerBackups backups;

  int count() {
    final db = sqlite3.open(p.join(backups.dataDirectory, 'data.db'));
    final n = db.select('SELECT count(*) FROM records').first.values.first;
    db.close();
    return n as int;
  }

  void sql(String query) {
    final db = sqlite3.open(p.join(backups.dataDirectory, 'data.db'));
    db.execute(query);
    db.close();
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('obwod');
    backups = ServerBackups(p.join(dir.path, 'serwer'));
    File(p.join(backups.dataDirectory, 'storage', 'a', 'f.jpg'))
      ..createSync(recursive: true)
      ..writeAsStringSync('zdjęcie');
    sql('CREATE TABLE records(x)');
    sql('INSERT INTO records VALUES (1), (2)');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  List<String> names(String root, String kind) => [
    for (final f in Directory(p.join(root, kind)).listSync())
      p.basename(f.path),
  ]..sort();

  test('7 dziennych, 4 tygodniowe, 3 miesięczne i druga kopia', () async {
    final other = Directory(p.join(dir.path, 'drugi'))..createSync();
    backups.second = other.path;
    for (var i = 0; i < 100; i++) {
      await backups.run(DateTime(2027, 1, 1 + i, 3));
    }
    expect(names(backups.directory, 'dzienne'), hasLength(7));
    expect(names(backups.directory, 'dzienne').last, 'obwod-2027-04-10.zip');
    expect(names(backups.directory, 'tygodniowe'), hasLength(4));
    expect(names(backups.directory, 'miesieczne'), [
      'obwod-2027-02-01.zip',
      'obwod-2027-03-01.zip',
      'obwod-2027-04-01.zip',
    ]);
    final copy = p.join(other.path, 'obwod');
    expect(names(copy, 'dzienne'), hasLength(14));
    expect(names(copy, 'tygodniowe'), hasLength(8));
    expect(backups.state['druga'], contains('wysłana'));
    expect(backups.state['proba'], contains('udana'));
  });

  test('odłączony drugi dysk nie psuje kopii na miejscu', () async {
    backups.second = p.join(dir.path, 'nie-ma');
    expect(backups.due(DateTime(2027, 1, 1)), isTrue);
    await backups.run(DateTime(2027, 1, 1));
    expect(backups.due(DateTime(2027, 1, 1)), isFalse);
    expect(backups.state['druga'], contains('NIEUDANA'));
    expect(Directory(p.join(dir.path, 'nie-ma')).existsSync(), isFalse);
  });

  test('przywracanie wraca do kopii i odkłada obecne dane', () async {
    await backups.run(DateTime(2027, 1, 1));
    sql('DELETE FROM records');
    File(p.join(backups.dataDirectory, 'storage', 'a', 'f.jpg')).deleteSync();
    await backups.restore(backups.files.first);
    expect(count(), 2);
    expect(
      File(p.join(backups.dataDirectory, 'storage', 'a', 'f.jpg'))
          .readAsStringSync(),
      'zdjęcie',
    );
    expect(
      Directory(backups.serverDirectory)
          .listSync()
          .where((e) => e.path.contains('przed-przywroceniem')),
      hasLength(1),
    );
  });

  test('zepsuta kopia niczego nie zmienia', () async {
    await backups.run(DateTime(2027, 1, 1));
    final file = backups.files.first..writeAsStringSync('śmieci');
    sql('INSERT INTO records VALUES (3)');
    await expectLater(backups.restore(file), throwsA(anything));
    await expectLater(backups.test(), throwsFormatException);
    expect(count(), 3);
  });
}
