import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/updates/updater.dart';

Map<String, dynamic> release(String v, List<String> names) => {
  'tag_name': 'v$v',
  'draft': false,
  'assets': [
    for (final n in names)
      {'name': n, 'browser_download_url': 'https://example.invalid/$n'},
  ],
};

void main() {
  test('wybór wydania', () {
    final list = [
      release('0.1.9', ['obwod-0.1.9-linux.tar.gz', 'SHA256SUMS']),
      release('0.1.10', [
        'obwod-0.1.10-TESTOWY.apk',
        'obwod-0.1.10-windows-setup.exe',
        'SHA256SUMS',
      ]),
      release('0.1.2', ['obwod-0.1.2.apk', 'SHA256SUMS']),
    ];
    expect(pickUpdate(list, 'linux', '0.1.3')!.version, '0.1.9');
    expect(pickUpdate(list, 'windows', '0.1.3')!.version, '0.1.10');
    expect(pickUpdate(list, 'android', '0.1.3'), isNull);
    expect(pickUpdate(list, 'linux', '0.1.9'), isNull);
    expect(compareVersions('0.1.10', '0.1.9'), 1);
    expect(sumFor('abc  obwod-1.apk\ndef *x\n', 'obwod-1.apk'), 'abc');
    expect(sumFor('abc  inny', 'x'), isNull);
  });

  testWidgets('tryb ciemny przełącza się i zapisuje', (t) async {
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final db = openDatabase(null);
    await t.pumpWidget(ObwodApp(AppData(db, '.')));
    await t.tap(find.text('Ustawienia'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Ciemny'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.text('Ciemny'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ciemny'));
    await t.pumpAndSettle();
    expect(
      Theme.of(t.element(find.text('Ciemny'))).brightness,
      Brightness.dark,
    );
    expect(AppData(db, '.').theme.value, ThemeMode.dark);
    expect(t.takeException(), isNull);
  });
}
