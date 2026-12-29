import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/ui/files_section.dart';
import 'package:obwod/modules/protocols/ui/performer_picks.dart';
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

  testWidgets('gwiazdka zmienia osobę domyślną razem ze skanem', (t) async {
    t.view.physicalSize = const Size(1200, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('obwod');
    addTearDown(() => dir.deleteSync(recursive: true));
    final app = AppData(openDatabase(null), dir.path);
    app.settings.set('proto.inspector', 'Anna Testowa');
    savePerson(app, 'inspector', (name: 'Jan Próbny', cert: '', valid: ''));
    final files = ProtocolFiles(dir.path);
    files.scan('E').writeAsStringSync('anna');
    await t.pumpWidget(MaterialApp(home: ProtocolDataScreen(app)));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.byTooltip('Ustaw jako domyślne'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(app.settings.get('proto.inspector'), 'Jan Próbny');
    expect(otherPeople(app, 'inspector').single.name, 'Anna Testowa');
    expect(files.scan('E').existsSync(), isFalse);
    expect(
      files
          .scan('E', personScan('inspector', 'Anna Testowa'))
          .readAsStringSync(),
      'anna',
    );
  });

  test('świadectwo może być PDF-em, inne pliki nie', () async {
    final dir = Directory.systemTemp.createTempSync('obwod');
    addTearDown(() => dir.deleteSync(recursive: true));
    final files = ProtocolFiles(dir.path);
    final pdf = '%PDF-1.7 test'.codeUnits;
    await files.setScan('E', pdf);
    expect((await files.read()).single.$2, pdf);
    await expectLater(files.setScan('D', [1, 2, 3]), throwsFormatException);
  });

  testWidgets('osobę i miernik wybiera się w protokole i nad pomiarami', (
    t,
  ) async {
    t.view.physicalSize = const Size(900, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.settings.set('proto.inspector', 'Anna Testowa');
    saveMeter(app, (name: 'Miernik B', serial: '12', calibration: ''));
    final p = Protocol();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) => PerformerBar(
              app,
              p,
              change: ([update]) => set(() => update?.call()),
              onAdd: () {},
            ),
          ),
        ),
      ),
    );
    await t.tap(find.textContaining('Mierzy: wybierz'));
    await t.pumpAndSettle();
    await t.tap(find.text('Anna Testowa'));
    await t.tap(find.text('Miernik B, 12'));
    await t.pumpAndSettle();
    expect(p.inspector, 'Anna Testowa');
    expect(p.meter, 'Miernik B');
    expect(p.text('meterSerial'), '12');
    await t.tap(find.text('Gotowe'));
    await t.pumpAndSettle();
    expect(find.textContaining('Mierzy: Anna Testowa'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
