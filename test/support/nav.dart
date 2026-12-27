import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Otwiera moduł z dowolnego miejsca: z menu bocznego, dolnego paska albo
/// przez „Więcej”.
Future<void> openModule(WidgetTester t, String label) async {
  while (find.byType(BackButton).evaluate().isNotEmpty) {
    await t.pageBack();
    await t.pumpAndSettle();
  }
  final bar = find.byType(NavigationBar);
  Finder onBar(String text) =>
      find.descendant(of: bar, matching: find.text(text));
  if (bar.evaluate().isEmpty) {
    await t.tap(find.widgetWithText(ListTile, label).first);
  } else if (onBar(label).evaluate().isNotEmpty) {
    await t.tap(onBar(label));
  } else {
    await t.tap(onBar('Więcej'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text(label));
    await t.tap(find.text(label));
  }
  await t.pumpAndSettle();
}
