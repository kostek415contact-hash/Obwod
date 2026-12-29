import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/server/ui/versions_screen.dart';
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
}
