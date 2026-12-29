import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/series_dialog.dart';

void main() {
  for (final (name, size) in [
    ('na telefonie', const Size(400, 2400)),
    ('na komputerze', const Size(1920, 1400)),
  ]) {
    testWidgets('seria $name: modele pasują do wybranego producenta', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => askSeries(context, Protocol()),
              child: const Text('seria'),
            ),
          ),
        ),
      );
      await t.tap(find.text('seria'));
      await t.pumpAndSettle();
      Future<void> pick(String text, {int at = 0}) async {
        final chip = find.text(text).at(at);
        await t.ensureVisible(chip);
        await t.tap(chip);
        await t.pumpAndSettle();
      }

      expect(find.text('iC60N'), findsNothing);
      await pick('Schneider');
      expect(find.text('iC60N'), findsOneWidget);
      await pick('iC60N');
      final model = find.widgetWithText(TextField, 'Model zabezpieczenia');
      String typed() => t.widget<TextField>(model).controller!.text;
      expect(typed(), 'iC60N');
      // zmiana producenta czyści model i podmienia podpowiedzi
      await pick('Hager');
      expect(typed(), '');
      expect(find.text('iC60N'), findsNothing);
      expect(find.text('MBN'), findsOneWidget);
    });
  }
}
