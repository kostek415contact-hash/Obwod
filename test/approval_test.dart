import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/ui/approval.dart';
import 'package:obwod/modules/sync/ui/sync_screen.dart';
import 'package:obwod/modules/updates/data/updater.dart';
import 'package:obwod/modules/updates/ui/update_screen.dart';
import 'package:obwod/modules/users/data/access.dart';

void _worker(AppData app, Set<String> perms) {
  app.settings.set('sync.role', 'worker');
  app.settings.set('sync.perms', encodePerms(perms));
  app.settings.set('sync.email', 'pracownik@test.pl');
}

void main() {
  test('stan zapisuje się z protokołem i nie zmienia odcisku', () {
    final app = AppData(openDatabase(null), '.');
    final p = blankProtocol(app);
    final print = p.fingerprint;
    p.mark('approved', 'Szef');
    app.protocols.save(p);
    final back = app.protocols.byId(p.id)!;
    expect(back.approved, isTrue);
    expect(back.fingerprint, print);
    expect(back.stateLabel, 'zatwierdzony');
  });

  test('kto może zatwierdzać i kiedy protokół jest zablokowany', () {
    final app = AppData(openDatabase(null), '.');
    final p = blankProtocol(app)..mark('submitted', 'Jan');
    _worker(app, starterGroups()['Pomiarowiec']!);
    expect(app.access.approves, isFalse);
    expect(isLocked(app, p), isTrue);
    _worker(app, starterGroups()['Sprawdzający']!);
    expect(app.access.approves, isTrue);
    expect(isLocked(app, p), isFalse);
    p.mark('approved', 'Ola');
    expect(isLocked(app, p), isTrue);
  });

  test('tylko moi klienci: ze zleceń i dodani tutaj', () {
    final app = AppData(openDatabase(null), '.');
    final other = Client(name: 'Obcy');
    app.clients.save(other);
    final hidden = blankProtocol(app)..clientId = other.id;
    app.protocols.save(hidden);
    _worker(app, {...starterGroups()['Pomiarowiec']!, 'client.mine'});
    expect(app.clients.all(), isEmpty);
    expect(app.protocols.peek(), isEmpty);
    // numer nowego protokołu liczy też ukryte
    expect(blankProtocol(app).number, startsWith('2/'));
    app.clients.save(Client(name: 'Mój'));
    expect(app.clients.all().single.name, 'Mój');
    _worker(app, starterGroups()['Pomiarowiec']!);
    expect(app.clients.all(), hasLength(2));
  });

  testWidgets('ekrany stanu na telefonie', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final p = blankProtocol(app)..mark('approved', 'Szef');
    await t.pumpWidget(
      MaterialApp(
        home: LockedProtocol(app, p, change: (f) => f(), onPdf: () {}),
      ),
    );
    expect(find.text('Zatwierdzony'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(MaterialApp(home: SyncScreen(app)));
    await t.pumpAndSettle();
    expect(find.text('Praca na lokalnej kopii'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(
      MaterialApp(
        home: UpdateScreen(
          app,
          find: () async => Update('9.9.9', 'x', 'https://x', 'sum'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Jest wersja 9.9.9'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('linijka „Zatwierdził” i wartości osobno', () {
    final p = Protocol(clientId: 'c', title: 't');
    expect(p.approvalLine, isEmpty);
    p.mark('approved', 'Jan Testowy');
    expect(p.approvalLine, startsWith('Zatwierdził: Jan Testowy, '));
    final row = addOtherRow(p, 'r1')
      ..set('wartosci', 'l [m]: 12; ρ: 50;  opis');
    expect(row.values, [('l [m]', '12'), ('ρ', '50'), ('', 'opis')]);
    row.setValues([('l [m]', '13;5'), ('', 'opis')]);
    expect(row.get('wartosci'), 'l [m]: 13,5; opis');
  });
}
