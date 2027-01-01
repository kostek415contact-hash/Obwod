import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/server/data/proxmox.dart';
import 'package:obwod/modules/server/data/pve_store.dart';
import 'package:obwod/modules/server/ui/new_server_screen.dart';
import 'package:obwod/modules/server/ui/proxmox_cards.dart';

class _Pve extends Proxmox {
  _Pve(super.config);
  bool running = true;

  @override
  Future<PveStatus> status() async => (
    name: 'obwod',
    running: running,
    uptime: 100,
    cpu: 0.04,
    cores: 1,
    memory: 120 << 20,
    maxMemory: 512 << 20,
    disk: 2 << 30,
    maxDisk: 8 << 30,
    onBoot: true,
  );
  @override
  Future<List<PveSnapshot>> snapshots() async => [
    (name: 'obwod-1', description: 'Przed zmianą', time: DateTime(2026, 9, 1)),
  ];
  @override
  Future<void> stop() async => running = false;
}

void main() {
  late AppData app;
  setUp(() => app = AppData(openDatabase(null), '/tmp/nic'));

  testWidgets('bez tokenu: polecenie dla numeru kontenera i zły kod', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: ProxmoxCards(app))),
      ),
    );
    await t.enterText(find.byType(TextField).first, '105');
    await t.pump();
    expect(find.textContaining('obwod token 105'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'zły kod');
    await t.ensureVisible(find.text('Połącz'));
    await t.tap(find.text('Połącz'));
    await t.pumpAndSettle();
    expect(find.textContaining('To nie jest kod'), findsOneWidget);
    expect(loadPve(app), isNull);
  });

  testWidgets('z tokenem: stan, pytanie przed zatrzymaniem', (t) async {
    await savePve(
      app,
      PveConfig.parse(
        'obwod-pve|https://192.168.1.5:8006|pve|105|u@pve!a|abc|',
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ProxmoxCards(app, open: _Pve.new)),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Kontener 105 · obwod'), findsOneWidget);
    expect(find.text('Przed zmianą'), findsOneWidget);
    await t.tap(find.text('Zatrzymaj'));
    await t.pumpAndSettle();
    expect(find.textContaining('Zatrzymać serwer?'), findsOneWidget);
    await t.tap(find.text('Tak'));
    await t.pumpAndSettle();
    expect(find.textContaining('zatrzymany'), findsOneWidget);
    // token nie trafia do bazy
    final rows = app.db.select('SELECT * FROM settings');
    expect(rows.map((r) => '${r.values}').join(), isNot(contains('abc')));
  });

  testWidgets('nowy serwer: szukanie pokazuje znalezione', (t) async {
    t.view.physicalSize = const Size(420, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: NewServerScreen(
          app,
          addresses: () async => ['192.168.1.10'],
          find: (_) async => ['http://192.168.1.20:8090'],
        ),
      ),
    );
    await t.ensureVisible(find.text('Szukaj w sieci domowej'));
    await t.pumpAndSettle();
    await t.tap(find.text('Szukaj w sieci domowej'));
    await t.pumpAndSettle();
    expect(find.text('http://192.168.1.20:8090'), findsOneWidget);
    // wybrany adres trafia do formularza logowania
    await t.ensureVisible(find.text('http://192.168.1.20:8090'));
    await t.tap(find.text('http://192.168.1.20:8090'));
    await t.pumpAndSettle();
    expect(
      find.widgetWithText(TextField, 'http://192.168.1.20:8090'),
      findsOneWidget,
    );
  });
}
