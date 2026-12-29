import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/server/data/discover.dart';
import 'package:obwod/modules/server/data/proxmox.dart';

import 'support/fake_proxmox.dart';

void main() {
  test('kod z konsoli i pola wpisane ręcznie', () {
    final print = List.filled(32, 'AB').join(':');
    final c = PveConfig.parse(
      ' obwod-pve|https://192.168.1.5:8006|pve|105|obwod@pve!obwod105|a1b2-c3|$print\n',
    );
    expect(c.vmid, 105);
    expect(c.fingerprint, 'ab' * 32);
    expect(() => PveConfig.parse('cokolwiek'), throwsFormatException);
    for (final bad in [
      'obwod-pve|http://192.168.1.5:8006|pve|105|u@pve!a|s|$print',
      'obwod-pve|https://192.168.1.5:8006|pve/../x|105|u@pve!a|s|$print',
      'obwod-pve|https://192.168.1.5:8006|pve|x|u@pve!a|s|$print',
      'obwod-pve|https://192.168.1.5:8006|pve|105|u@pve!a\r\nx: 1|s|$print',
      'obwod-pve|https://192.168.1.5:8006|pve|105|u@pve!a|s|1234',
    ]) {
      expect(() => PveConfig.parse(bad), throwsFormatException, reason: bad);
    }
  });

  test('stan, zasilanie, migawki i przydział', () async {
    final fake = await FakeProxmox.start();
    addTearDown(fake.stop);
    final pve = Proxmox(fake.config, poll: Duration.zero);

    var s = await pve.status();
    expect(s.name, 'obwod');
    expect(s.running, isTrue);
    expect(s.onBoot, isTrue);
    expect(s.maxMemory, 512 << 20);

    await pve.stop();
    expect((await pve.status()).running, isFalse);
    await pve.start();
    await pve.reboot();

    await pve.resize(cores: 2, memory: 1024);
    s = await pve.status();
    expect((s.cores, s.maxMemory >> 20), (2, 1024));

    await pve.snapshot(DateTime(2026, 12, 29, 8, 5, 3));
    final snaps = await pve.snapshots();
    expect(snaps.map((x) => x.name), ['obwod-20261229-080503', 'stara']);

    // cofnięcie zatrzymuje kontener, program go uruchamia
    await pve.rollback('stara');
    expect(fake.rolledBack, 'stara');
    expect((await pve.status()).running, isTrue);

    await pve.deleteSnapshot('stara');
    expect(await pve.snapshots(), hasLength(1));
  });

  test('błędy: zły token i zadanie zakończone niepowodzeniem', () async {
    final fake = await FakeProxmox.start();
    addTearDown(fake.stop);
    fake.taskResult = 'snapshot feature is not available';
    await expectLater(
      Proxmox(fake.config, poll: Duration.zero).snapshot(DateTime(2026)),
      throwsA(
        isA<PveException>().having(
          (e) => e.message,
          'treść',
          contains('snapshot feature'),
        ),
      ),
    );
    final wrong = PveConfig.parse('obwod-pve|${fake.url}|pve|105|u@pve!a|zly|');
    await expectLater(
      Proxmox(wrong).status(),
      throwsA(
        isA<PveException>().having(
          (e) => e.message,
          'treść',
          contains('token'),
        ),
      ),
    );
  });

  test('szukanie serwera: tylko ten, który odpowiada jak PocketBase', () async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    final other = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => server.close(force: true));
    addTearDown(() => other.close(force: true));
    server.listen((r) {
      r.response
        ..write(jsonEncode({'code': 200, 'message': 'API is healthy.'}))
        ..close();
    });
    other.listen((r) {
      r.response
        ..write('<html>router</html>')
        ..close();
    });
    final found = await findServers(
      ['127.0.0.9'],
      ports: [server.port, other.port],
      probe: (host, port) => host == '127.0.0.1'
          ? probeServer(host, port)
          : Future<String?>.value(),
    );
    expect(found, ['http://127.0.0.1:${server.port}']);
  });
}
