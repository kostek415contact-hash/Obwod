import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Wspólny skrypt serwera: testowy bierze pliki z gałęzi test i nie rusza
/// głównego. Zamiast sqlite3, curl i systemctl udawane programy.
void main() {
  if (!Platform.isLinux) return;
  late Directory root;
  late Map<String, String> env;

  File at(String path) => File(p.join(root.path, path));
  String read(String path) =>
      at(path).existsSync() ? at(path).readAsStringSync() : '';

  setUp(() {
    root = Directory.systemTemp.createTempSync('serwer');
    for (final d in ['pb/pb_data', 'pb/pb_data_test', 'stubs', 'row']) {
      Directory(p.join(root.path, d)).createSync(recursive: true);
    }
    at('pb/pb_data_test/data.db').createSync();
    final stubs = {
      'sqlite3': r'''
for last; do :; done
case "$last" in
  "SELECT requested"*) cat "$ROW/requested" 2>/dev/null || true ;;
  "SELECT action "*) cat "$ROW/action" 2>/dev/null || true ;;
  .backup*) f=${last#*\'}; : > "${f%\'}" ;;
  "PRAGMA quick_check;") echo ok ;;
  *"requested=0"*) rm -f "$ROW/requested" ;;
  *) echo "$last" >> "$ROW/sql" ;;
esac''',
      'systemctl': r'echo "$*" >> "$ROW/systemctl"',
      // „pobiera” pliki z tego repozytorium i zapisuje, skąd
      'curl': r'''
echo "$4" >> "$ROW/curl"
cp "$REPO/${4#http://gh/}" "$3"''',
    };
    for (final e in stubs.entries) {
      at('stubs/${e.key}').writeAsStringSync('#!/bin/sh\n${e.value}\n');
      Process.runSync('chmod', ['755', p.join(root.path, 'stubs', e.key)]);
    }
    at('pb/pocketbase').writeAsStringSync('#!/bin/sh\n');
    Process.runSync('chmod', ['755', p.join(root.path, 'pb/pocketbase')]);
    env = {
      'PATH': '${root.path}/stubs:${Platform.environment['PATH']}',
      'ROW': p.join(root.path, 'row'),
      'REPO': Directory.current.path,
      'TOOLS_URL': 'http://gh',
      'PB_DIR': p.join(root.path, 'pb'),
      'KOPIE_DIR': p.join(root.path, 'kopie'),
      'BIN_DIR': p.join(root.path, 'bin'),
      'UNIT_DIR': p.join(root.path, 'units'),
    };
  });
  tearDown(() => root.deleteSync(recursive: true));

  void run(String command) {
    final r = Process.runSync('sh', [
      'tools/serwer.sh',
      command,
    ], environment: env);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
  }

  test('testowy ma własne zmiany serwera i usługę, główny nietknięty', () {
    run('test');
    final all = Directory('server/pb_migrations')
        .listSync()
        .map((f) => p.basename(f.path))
        .toSet();
    expect(
      Directory(p.join(root.path, 'pb/test_migrations'))
          .listSync()
          .map((f) => p.basename(f.path))
          .toSet(),
      all,
      reason: 'lista w serwer.sh musi mieć wszystkie migracje',
    );
    expect(
      read('units/pocketbase-test.service'),
      contains('--migrationsDir=${root.path}/pb/test_migrations'),
    );
    expect(at('units/pocketbase.service').existsSync(), isFalse);
    expect(
      Directory(p.join(root.path, 'pb/pb_migrations')).existsSync(),
      isFalse,
    );
    expect(read('row/systemctl'), isNot(contains('restart pocketbase\n')));
    expect(at('bin/obwod-serwer').existsSync(), isTrue);
    expect(read('row/sql'), contains('disk_total='));
  });

  test('prośby z bazy testowej: czyszczenie tak, aktualizacja systemu nie', () {
    at('row/requested').writeAsStringSync('1');
    at('row/action').writeAsStringSync('system');
    run('prosba');
    expect(read('row/sql'), isNot(contains('DELETE')));
    expect(read('row/systemctl'), isEmpty);

    at('row/requested').writeAsStringSync('1');
    at('row/action').writeAsStringSync('wyczysc-test');
    run('prosba');
    expect(read('row/sql'), contains('DELETE FROM changes;'));
    expect(read('row/systemctl'), contains('stop pocketbase-test'));
    expect(read('row/systemctl'), contains('start pocketbase-test'));
    expect(
      Directory(p.join(root.path, 'kopie/testowa/przed-wyczyszczeniem'))
          .listSync(),
      hasLength(1),
    );
  });
}
