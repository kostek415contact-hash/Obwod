import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/gaps.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/usb_warning.dart';

void main() {
  testWidgets('ostrzeżenie zostaje do potwierdzenia', (t) async {
    for (final width in [360.0, 1200.0]) {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final p = Protocol(forms: {usbCheckKey: '1'});
      expect(gaps(p).first.text, startsWith('Porównaj z miernikiem'));
      await t.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, set) => Column(
                children: [
                  UsbCheckBanner(
                    p,
                    change: ([update]) => set(() => update?.call()),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('nie został sprawdzony'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Sprawdziłem'));
      await t.pumpAndSettle();
      await t.tap(find.byType(FilledButton).last);
      await t.pumpAndSettle();
      expect(find.textContaining('nie został sprawdzony'), findsNothing);
      expect(p.forms, isNot(contains(usbCheckKey)));
    }
  });
}
