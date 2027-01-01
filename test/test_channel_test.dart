import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/updates/data/updater.dart';

import '../tools/kanal_testowy.dart';

void main() {
  test('wersja testowa zmienia nazwę, identyfikator i ikony', () {
    final copy = Directory.systemTemp.createTempSync('kanal');
    addTearDown(() => copy.deleteSync(recursive: true));
    for (final path in [
      ...replacements.keys,
      ...icons.values,
      for (final name in icons.keys) 'tools/ikona-test/$name',
    ]) {
      File('${copy.path}/$path').parent.createSync(recursive: true);
      File(path).copySync('${copy.path}/$path');
    }
    applyTestChannel(copy);
    String read(String path) => File('${copy.path}/$path').readAsStringSync();
    expect(read('android/app/build.gradle.kts'), contains('.obwod.test"'));
    expect(read('tools/install.sh'), contains('.local/opt/obwod-test"'));
    expect(read('tools/install.sh'), isNot(contains('.local/opt/obwod"')));
    expect(
      File('${copy.path}/tools/windows.iss').readAsBytesSync().take(3),
      File('tools/windows.iss').readAsBytesSync().take(3),
    );
  });

  test('każda wersja widzi tylko swoje aktualizacje', () {
    const sums =
        'aa  obwod-1.2.0.apk\n'
        'bb  obwod-test-1.1.0.57.apk\n'
        'cc  obwod-test-1.1.0.57-linux.tar.gz\n';
    expect(
      pickUpdate(sums, 'android', '1.1.0', test: false)!.fileName,
      'obwod-1.2.0.apk',
    );
    final u = pickUpdate(sums, 'android', '1.1.0.56', test: true)!;
    expect(u.version, '1.1.0.57');
    expect(u.url, endsWith('/download/testowa/obwod-test-1.1.0.57.apk'));
    expect(pickUpdate(sums, 'android', '1.1.0.57', test: true), isNull);
    expect(pickUpdate(sums, 'linux', '1.1.0.1', test: true)!.sha256sum, 'cc');
    expect(compareVersions('1.1.0.10', '1.1.0.9'), 1);
  });
}
