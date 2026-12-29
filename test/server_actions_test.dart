import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Skrypt serwera: z prośby w bazie wykonuje tylko czynności ze swojej listy.
/// Zamiast sqlite3 udawany program trzyma pola w plikach.
void main() {
  if (!Platform.isLinux) return;
  late Directory root;
  late Map<String, String> env;

  String field(String name) => File(p.join(root.path, 'row', name)).existsSync()
      ? File(p.join(root.path, 'row', name)).readAsStringSync().trim()
      : '';
  void set(String name, String value) =>
      File(p.join(root.path, 'row', name)).writeAsStringSync(value);

  setUp(() {
    root = Directory.systemTemp.createTempSync('kopie');
    for (final d in ['row', 'pb/pb_data', 'bin', 'units', 'stubs']) {
      Directory(p.join(root.path, d)).createSync(recursive: true);
    }
    File(p.join(root.path, 'pb/pb_data/data.db-wal')).createSync();
    final stubs = {
      // odpowiada na SELECT pole i UPDATE pole='…'
      'sqlite3': r'''
for last; do :; done
case "$last" in
  "SELECT requested"*) cat "$ROW/requested" 2>/dev/null || true ;;
  "SELECT action_arg"*) cat "$ROW/action_arg" 2>/dev/null || true ;;
  "SELECT action "*) cat "$ROW/action" 2>/dev/null || true ;;
  "SELECT night"*) cat "$ROW/night" 2>/dev/null || true ;;
  "SELECT hour"*) cat "$ROW/settings" 2>/dev/null || true ;;
  *"requested=0"*) rm -f "$ROW/requested" "$ROW/action" "$ROW/action_arg" ;;
  *) echo "$last" >> "$ROW/sql" ;;
esac''',
      'systemctl': 'exit 0',
      'apt-get': 'exit 0',
      'curl': 'exit 0',
      'journalctl': 'exit 0',
    };
    for (final e in stubs.entries) {
      final f = File(p.join(root.path, 'stubs', e.key))
        ..writeAsStringSync('#!/bin/sh\n${e.value}\n');
      Process.runSync('chmod', ['755', f.path]);
    }
    final pb = File(p.join(root.path, 'pb/pocketbase'))
      ..writeAsStringSync('#!/bin/sh\necho "pocketbase version 0.43.3"\n');
    Process.runSync('chmod', ['755', pb.path]);
    env = {
      'PATH': '${root.path}/stubs:${Platform.environment['PATH']}',
      'ROW': p.join(root.path, 'row'),
      'PB_DIR': p.join(root.path, 'pb'),
      'KOPIE_DIR': p.join(root.path, 'kopie'),
      'KOPIE_CONF': p.join(root.path, 'conf'),
      'BIN_DIR': p.join(root.path, 'bin'),
      'UNIT_DIR': p.join(root.path, 'units'),
      'APT_CONF': p.join(root.path, 'apt'),
      'SKIP_SERVICE': '1',
    };
    final r = Process.runSync('sh', [
      'tools/serwer-kopie.sh',
    ], environment: env);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });
  tearDown(() => root.deleteSync(recursive: true));

  void ask(String action, [String arg = '']) {
    set('action', action);
    set('action_arg', arg);
    final r = Process.runSync('${root.path}/bin/obwod-kopia', [
      'prosba',
    ], environment: env);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    // prośba znika także po nieudanej czynności
    expect(field('action'), '');
  }

  String history() {
    final f = File(p.join(root.path, 'kopie/historia.txt'));
    return f.existsSync() ? f.readAsStringSync() : '';
  }

  test('ustawienia: tylko liczby z zakresu', () {
    set('settings', '4 10 5 6');
    set('night', '1');
    ask('');
    final conf = File(p.join(root.path, 'conf')).readAsStringSync();
    expect(conf, contains('DZIENNE=10'));
    expect(conf, contains('GODZINA=4'));
    expect(
      File(p.join(root.path, 'units/obwod-kopia.timer.d/godzina.conf'))
          .readAsStringSync(),
      contains('04:30'),
    );
    expect(
      File(p.join(root.path, 'apt')).readAsStringSync(),
      contains('Unattended-Upgrade "1"'),
    );
    set('settings', r'99 $(reboot) 1 1');
    ask('');
    expect(
      File(p.join(root.path, 'conf')).readAsStringSync(),
      contains('DZIENNE=10'),
    );
  });

  test('obce czynności i nazwy plików są odrzucane', () {
    ask('rm -rf /', '');
    expect(history(), isNot(contains('rm')));
    ask('przywroc', '../../etc/passwd');
    ask('przywroc', 'glowna/dzienne/obwod-2000-01-01.tar.gz');
    expect('NIEUDANE'.allMatches(history()), hasLength(2));
    ask('pocketbase', '0.1.0');
    expect(history(), contains('PocketBase 0.1.0: NIEUDANE'));
    ask('pocketbase', r'1;reboot');
    expect(history(), isNot(contains('reboot')));
  });
}
