import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/sync/data/sync_result.dart';

/// Rekord, którego serwer ma na razie tylko kawałek, nie może przepaść.
void main() {
  test('klient przychodzi w dwóch kawałkach', () {
    AppData app() {
      final a = AppData(openDatabase(null), '.');
      a.settings.set('crdt.joined', '1');
      return a;
    }

    final a = app(), b = app();
    final client = Client(name: 'Podzielony', phone: '600100200');
    a.clients.save(client);
    a.sync.capture();
    final all = a.sync.stored('client', client.id);
    final half = all.length ~/ 2;
    b.sync.merge(all.sublist(0, half), SyncResult(), {});
    b.sync.merge(all.sublist(half), SyncResult(), {});
    expect(b.clients.all().single.name, 'Podzielony');
    expect(b.clients.all().single.phone, '600100200');
    expect(b.sync.hasPending(), isFalse);
  });
}
