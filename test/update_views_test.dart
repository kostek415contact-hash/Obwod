import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/updates/data/updater.dart';
import 'package:obwod/modules/updates/ui/update_dialog.dart';
import 'package:obwod/modules/updates/ui/update_views.dart';

void main() {
  const log =
      '# Zmiany\n\n## 1.0.2\n\n- przyszłość\n\n## 1.0.1\n\n- pierwsza linia\n'
      '  i dalszy ciąg.\n\nAkapit.\n\n## 1.0.0\n\n- wydanie\n\n## 0.80.0\n\n- stare\n';

  test('lista zmian: całe zdania i wszystkie pominięte wersje', () {
    expect(changesFor(log, '1.0.1'), ['pierwsza linia i dalszy ciąg.']);
    expect(changesSince(log, '0.80.0', '1.0.1'), [
      'pierwsza linia i dalszy ciąg.',
      'wydanie',
    ]);
  });

  testWidgets('okno nowej wersji mieści się na małym telefonie', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    bool? answer;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await askToUpdate(
              context,
              '9.9.9',
              Future.value([for (var i = 0; i < 20; i++) 'Zmiana numer $i']),
            ),
            child: const Text('otwórz'),
          ),
        ),
      ),
    );
    await t.tap(find.text('otwórz'));
    await t.pumpAndSettle();
    expect(find.text('Zmiana numer 0'), findsOneWidget);
    expect(find.textContaining('9.9.9'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.text('Później'));
    await t.pumpAndSettle();
    expect(answer, isFalse);
  });

  testWidgets('okno postępu pokazuje etapy', (t) async {
    final progress = ValueNotifier(downloadProgress(1048576, 2097152));
    await t.pumpWidget(MaterialApp(home: ProgressDialog('9.9.9', progress)));
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.arrow_circle_right), findsOneWidget);
    expect(find.byIcon(Icons.circle_outlined), findsNWidgets(2));
    expect(find.text('Pobieranie: 1,0 z 2,0 MB (50%)'), findsOneWidget);
  });
}
