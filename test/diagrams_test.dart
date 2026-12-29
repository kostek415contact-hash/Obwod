import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/instructions.dart';
import 'package:obwod/modules/protocols/ui/diagrams.dart';

void main() {
  testWidgets('każdy pomiar ma schemat, a ruch się kończy', (t) async {
    for (final i in instructions) {
      await t.pumpWidget(MaterialApp(home: MeasurementDiagram(i.id)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: i.id);
      expect(
        find.byType(AspectRatio),
        {'start', 'visual'}.contains(i.id) ? findsNothing : findsOneWidget,
        reason: i.id,
      );
    }
  });
}
