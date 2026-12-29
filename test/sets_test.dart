import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sets.dart';

void main() {
  test('budynek: poziom, nazwa miejsca, grupy i zapis', () {
    Circuit at(String b, String f) => Circuit(building: b, floor: f, room: 'R');
    final list = [at('Dom', 'Parter'), at('', 'Parter'), at('Dom', 'Piętro')];
    expect(
      [for (final g in groupCircuits(list)) placeName(g.floor, g.room)],
      ['Dom / Parter / R', 'Dom / Piętro / R', 'Parter / R'],
    );
    final back = Circuit.fromJson(list.first.toJson());
    expect([back.building, back.floor], ['Dom', 'Parter']);
    back.level = 'Piwnica';
    expect([back.building, back.floor], ['', 'Piwnica']);
    expect(list.first.blankCopy().building, 'Dom');
  });

  test('zestaw punktów nie przechowuje odczytów', () {
    final app = AppData(openDatabase(null), '.');
    final p = Protocol(
      circuits: [
        Circuit(name: 'Gniazdo 1', building: 'Dom', zs: .4)..note = 'x',
      ],
    );
    savePointSet(app, 'Mieszkanie', p);
    final c = pointSets(app)['Mieszkanie']!.circuits.single;
    expect([c.name, c.building, c.zs, c.note], ['Gniazdo 1', 'Dom', null, '']);
    removePointSet(app, 'Mieszkanie');
    expect(pointSets(app), isEmpty);
  });

  test('mierniki: domyślny i dodatkowy, wybór w protokole', () {
    final app = AppData(openDatabase(null), '.');
    app.settings.set('proto.meter', 'A');
    app.settings.set('proto.meterSerial', '1');
    saveMeter(app, (name: 'B', serial: '2', calibration: '01.01.2028'));
    expect([for (final m in meters(app)) m.name], ['A', 'B']);
    final p = Protocol();
    useMeter(p, meters(app).last);
    expect(
      [p.meter, p.text('meterSerial'), p.text('meterCalibration')],
      ['B', '2', '01.01.2028'],
    );
    removeMeter(app, '2');
    expect(meters(app), hasLength(1));
  });
}
