import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/updates/data/updater.dart';

import 'support/nav.dart';

void main() {
  test('wybór pliku z SHA256SUMS', () {
    const sums =
        'aa  obwod-0.1.10-TESTOWY.apk\n'
        'bb  obwod-0.1.10-linux.tar.gz\n'
        'cc  obwod-0.1.10-windows-setup.exe\n';
    final u = pickUpdate(sums, 'linux', '0.1.9')!;
    expect(u.version, '0.1.10');
    expect(u.sha256sum, 'bb');
    expect(
      u.url,
      'https://github.com/kostek415contact-hash/Obwod/releases/download/'
      'v0.1.10/obwod-0.1.10-linux.tar.gz',
    );
    expect(pickUpdate(sums, 'windows', '0.1.9')!.sha256sum, 'cc');
    expect(pickUpdate(sums, 'android', '0.1.9'), isNull);
    expect(pickUpdate(sums, 'linux', '0.1.10'), isNull);
    expect(compareVersions('0.1.10', '0.1.9'), 1);
    expect(sumFor('abc  inny', 'x'), isNull);
    final half = downloadProgress(1048576, 2097152);
    expect(half.label, 'Pobieranie: 1,0 z 2,0 MB (50%)');
    expect(half.done, 0.5);
    expect(downloadProgress(1048576, -1).done, isNull);
  });

  testWidgets('tryb ciemny przełącza się i zapisuje', (t) async {
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final db = openDatabase(null);
    await t.pumpWidget(ObwodApp(AppData(db, '.')));
    await openModule(t, 'Ustawienia');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Wygląd'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.text('Wygląd'));
    await t.pumpAndSettle();
    await t.tap(find.text('Wygląd'));
    await t.pumpAndSettle();
    await t.tap(find.text('Noc'));
    await t.pumpAndSettle();
    expect(Theme.of(t.element(find.text('Noc'))).brightness, Brightness.dark);
    expect(AppData(db, '.').look.value.theme, 'noc');
    expect(t.takeException(), isNull);
  });
}
