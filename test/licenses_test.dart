import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/settings/ui/licenses.dart';

void main() {
  testWidgets('ekran licencji się otwiera', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => showLicenses(c),
            child: const Text('Licencje'),
          ),
        ),
      ),
    );
    await t.tap(find.text('Licencje'));
    await t.pumpAndSettle();
    expect(find.text('Obwód'), findsWidgets);
    expect(find.textContaining('Wszelkie prawa zastrzeżone'), findsOneWidget);
  });
}
