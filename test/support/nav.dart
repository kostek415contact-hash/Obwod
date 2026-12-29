import 'package:flutter/material.dart';
import 'package:obwod/modules/protocols/ui/new_panel.dart';
import 'package:obwod/modules/protocols/ui/step_bar.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';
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

/// Krok protokołu: zakładka u góry albo, na szerokim ekranie, menu po lewej.
Finder protocolStep(String name) {
  final rail = find.descendant(
    of: find.byType(StepRail),
    matching: find.text(name),
  );
  if (rail.evaluate().isNotEmpty) return rail;
  final number = stepNames.indexOf(name) + 1;
  return find.textContaining('$number. $name');
}

/// Nowy protokół: przycisk na dole albo panel obok listy na szerokim ekranie.
Future<void> newProtocol(WidgetTester t) async {
  final panel = find.byType(NewProtocolPanel);
  await t.tap(
    panel.evaluate().isEmpty
        ? find.text('Nowy protokół')
        : find.descendant(of: panel, matching: find.text('Utwórz')),
  );
}
