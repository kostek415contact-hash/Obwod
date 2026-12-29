import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/ui/files_section.dart';
import 'package:obwod/modules/sync/data/documents.dart';

void main() {
  test('wybrana druga osoba zostaje po przepisaniu danych', () {
    final app = AppData(openDatabase(null), '.');
    app.settings.set('proto.inspector', 'Anna Testowa');
    app.settings.set('proto.inspectorCert', 'E-1');
    savePerson(app, 'inspector', (name: 'Jan Próbny', cert: 'E-2', valid: ''));
    expect(people(app, 'inspector').map((p) => p.name), [
      'Anna Testowa',
      'Jan Próbny',
    ]);
    expect(people(app, 'supervisor'), isEmpty);
    final p = Protocol();
    usePerson(p, 'inspector', people(app, 'inspector')[1]);
    applyProtocolData(app, p);
    expect(p.inspector, 'Jan Próbny');
    expect(p.text('inspectorCert'), 'E-2');
    // osoba przechodzi na drugie urządzenie
    final other = openDatabase(null);
    for (final e in readDocs(app.db, 'preset').entries) {
      writeDoc(other, 'preset', e.key, e.value);
    }
    expect(otherPeople(AppData(other, '.'), 'inspector').single.cert, 'E-2');
    removePerson(app, 'inspector', 'Jan Próbny');
    expect(people(app, 'inspector'), hasLength(1));
  });

  for (final width in [390.0, 1000.0, 1920.0]) {
    testWidgets('dane do protokołów na szerokości $width', (t) async {
      t.view.physicalSize = Size(width, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      savePerson(app, 'supervisor', (
        name: 'Jan Próbny',
        cert: 'D-7',
        valid: '',
      ));
      saveMeter(app, (name: 'Miernik B', serial: '12', calibration: ''));
      await t.pumpWidget(MaterialApp(home: ProtocolDataScreen(app)));
      await t.pumpAndSettle();
      expect(find.text('Jan Próbny'), findsOneWidget);
      expect(find.text('Dodaj osobę'), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
  }
}
