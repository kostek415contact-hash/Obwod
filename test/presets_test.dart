import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/notify.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/preset_store.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/sync/data/documents.dart';

void main() {
  test('zestawy i mierniki przechodzą między bazami jako rekordy', () {
    final a = AppData(openDatabase(null), '.');
    final b = AppData(openDatabase(null), '.');
    savePointSet(
      a,
      'Mieszkanie',
      Protocol(
        circuits: [Circuit(name: 'Gniazdo', room: 'Kuchnia')],
      ),
    );
    saveMeter(a, (name: 'Miernik B', serial: 'X2', calibration: ''));
    a.settings.set('proto.meter', 'Miernik A');
    a.settings.set('proto.meterSerial', 'X1');
    a.settings.set('proto.meterCalibration', '01.02.2030');

    for (final e in readDocs(a.db, 'preset').entries) {
      writeDoc(b.db, 'preset', e.key, e.value);
    }
    expect(pointSets(b)['Mieszkanie']!.circuits.single.name, 'Gniazdo');
    expect(meters(b).map((m) => m.serial), ['X1', 'X2']);

    removePointSet(a, 'Mieszkanie');
    final gone = readDocs(a.db, 'preset')[presetId('set', 'Mieszkanie')]!;
    expect(gone.deleted, isTrue);
    writeDoc(b.db, 'preset', presetId('set', 'Mieszkanie'), gone);
    expect(pointSets(b), isEmpty);
  });

  test('zestawy zapisane przez starszą wersję trafiają do tabeli', () {
    final db = openDatabase(null);
    db.execute("INSERT INTO settings(key,value) VALUES('proto.meters',?)", [
      '{"N1":["Stary",""]}',
    ]);
    final app = AppData(db, '.');
    expect(meters(app).single.name, 'Stary');
    expect(app.settings.get('proto.meters'), isEmpty);
  });

  test('powiadomienia: 14 dni przed terminem i w dniu terminu', () {
    final app = AppData(openDatabase(null), '.');
    app.protocols.save(Protocol(title: 'Dom testowy')..nextDate = '20.03.2031');
    final list = notices(app, now: DateTime(2031, 1, 1));
    expect(list.map((n) => DateTime.fromMillisecondsSinceEpoch(n.at)), [
      DateTime(2031, 3, 6, 9),
      DateTime(2031, 3, 20, 9),
    ]);
    expect(notices(app, now: DateTime(2031, 3, 10)), hasLength(1));
  });

  test('załączniki protokołu zapisują się osobno od zdjęć', () {
    final app = AppData(openDatabase(null), '.');
    final p = Protocol(title: 'T');
    p.attachments.add('a' * 32);
    app.protocols.save(p);
    final read = app.protocols.all().single;
    expect(read.attachments, ['a' * 32]);
    expect(read.pictures, isEmpty);
  });

  test('serwer przyjmuje zestawy od pracownika', () {
    final rules = File('server/pb_migrations/1799500000_presets.js')
        .readAsStringSync();
    expect(rules, contains('@request.body.kind = "preset"'));
    expect(rules, contains('kind = "preset" ||'));
  });
}
