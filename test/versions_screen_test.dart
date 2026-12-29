import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/server/ui/versions_screen.dart';
import 'package:obwod/modules/server/ui/wipe_card.dart';
import 'package:obwod/modules/clients/data/clients.dart';

import 'package:obwod/modules/sync/ui/sync_screen.dart';
import 'package:obwod/modules/updates/data/updater.dart';

/// Wszystkie ekrany mieszczą się na telefonie i na komputerze.
void main() {
  for (final size in const [Size(360, 2400), Size(1366, 900)]) {
    testWidgets('wersje i synchronizacja, ${size.width}', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      await t.pumpWidget(
        MaterialApp(
          home: VersionsScreen(app, find: () async => null as Update?),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Wersje i kopie'), findsWidgets);
      expect(t.takeException(), isNull);
      await t.pumpWidget(MaterialApp(home: SyncScreen(app)));
      await t.pumpAndSettle();
      expect(find.text('Praca na lokalnej kopii'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('czyszczenie bez konta wymaga przepisania słowa', (t) async {
    final dir = Directory.systemTemp.createTempSync('czysc');
    addTearDown(() => dir.deleteSync(recursive: true));
    final app = AppData(openDatabase(null), dir.path);
    app.clients.save(Client(name: 'Jan Testowy'));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: WipeCard(app))),
      ),
    );
    await t.tap(find.text('Wyczyść…'));
    await t.pumpAndSettle();
    await t.tap(find.text('Wyczyść'));
    await t.pumpAndSettle();
    expect(find.textContaining('Przepisz słowo'), findsOneWidget);
    expect(app.clients.all(), hasLength(1));
    await t.enterText(find.byType(TextField), 'wyczyść');
    await t.tap(find.text('Wyczyść'));
    await t.pumpAndSettle();
    expect(app.clients.all(), isEmpty);
    expect(File('${dir.path}/przed-wyczyszczeniem.db').existsSync(), isTrue);
  });
}
