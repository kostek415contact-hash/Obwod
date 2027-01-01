import 'package:flutter_test/flutter_test.dart';

/// Pomiary otwierają się jako drzewo; to przechodzi do tabeli i list.
Future<void> showTable(WidgetTester t) async {
  final chip = find.text('Drzewo');
  if (chip.evaluate().isEmpty) return;
  await t.tap(chip.first);
  await t.pumpAndSettle();
}
