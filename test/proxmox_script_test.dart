import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/server/data/proxmox.dart';
import 'package:path/path.dart' as p;

/// Skrypt dla hosta Proxmox na udawanych poleceniach pct, pveum i reszcie.
void main() {
  if (!Platform.isLinux) return; // skrypt działa tylko na Linuksie
  late Directory root;
  late File log;

  setUp(() {
    root = Directory.systemTemp.createTempSync('pve');
    log = File(p.join(root.path, 'log'))..createSync();
    final stubs = {
      'id': 'echo 0',
      'pct': r'''
[ "$1 $2" = "status 999" ] && exit 2
case "$1 $*" in exec*hostname*) echo 192.168.1.50 ;; esac''',
      'pveum': r'''
case "$*" in
  "user token add"*) echo '{"full-tokenid":"x","value":"0a1b-2c3d"}' ;;
esac''',
      'pveam': r'''
case "$1" in
  available) echo "system          debian-11-standard_11.7-1_amd64.tar.zst"
             echo "system          debian-12-standard_12.7-1_amd64.tar.zst" ;;
esac''',
      'pvesm': r'''printf 'Name Type Status\nlocal-lvm lvmthin active\n' ''',
      'pvesh': 'echo 105',
      'openssl': r'echo "sha256 Fingerprint=$PRINT"',
      'hostname':
          r'''case "$1" in -s) echo pve ;; *) echo "192.168.1.5 " ;; esac''',
    };
    for (final e in stubs.entries) {
      final file = File(p.join(root.path, e.key))
        ..writeAsStringSync(
          '#!/bin/sh\necho "${e.key} \$*" >> "${log.path}"\n${e.value}\n',
        );
      Process.runSync('chmod', ['755', file.path]);
    }
    File(p.join(root.path, 'cert.pem')).createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<ProcessResult> run(List<String> args) => Process.run(
    'sh',
    ['tools/proxmox-obwod.sh', ...args],
    environment: {
      'PATH': '${root.path}:${Platform.environment['PATH']}',
      'CERT': p.join(root.path, 'cert.pem'),
      'PRINT': List.filled(32, '0F').join(':'),
    },
  );

  PveConfig code(ProcessResult r) => PveConfig.parse(
    (r.stdout as String).split('\n').firstWhere((l) => l.startsWith('obwod-')),
  );

  test('kod dla istniejącego kontenera: prawa tylko do niego', () async {
    final r = await run(['token', '105']);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final c = code(r);
    expect((c.url, c.node, c.vmid), ('https://192.168.1.5:8006', 'pve', 105));
    expect(c.tokenId, 'obwod@pve!obwod105');
    expect(c.secret, '0a1b-2c3d');
    final calls = log.readAsStringSync();
    expect(calls, contains('--privsep 1'));
    expect(calls, contains('acl modify /vms/105 --tokens obwod@pve!obwod105'));
    expect(calls, isNot(contains('pct create')));
  });

  test('nowy kontener: Debian 12, instalacja serwera i kod', () async {
    final r = await run([]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(code(r).vmid, 105);
    final calls = log.readAsStringSync();
    expect(calls, contains('debian-12-standard'));
    expect(calls, contains('--unprivileged 1 --onboot 1'));
    expect(calls, contains('pocketbase-setup.sh'));
    expect(calls, contains('serwer-auto.sh'));
    expect(r.stdout, contains('192.168.1.50:8090'));
  });

  test('zły numer kontenera', () async {
    expect((await run(['token', '10a'])).exitCode, isNot(0));
    expect((await run(['token', '999'])).exitCode, isNot(0));
    expect(log.readAsStringSync(), isNot(contains('token add')));
  });
}
