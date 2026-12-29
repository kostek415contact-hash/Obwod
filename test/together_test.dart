import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/settings/data/settings.dart';
import 'package:obwod/modules/sync/data/crdt/change_log.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';
import 'package:obwod/modules/sync/data/together.dart';
import 'package:obwod/modules/server/data/server_status.dart';
import 'package:obwod/modules/updates/data/updater.dart';

void main() {
  test('dwa urządzenia: różne pola zostają i magazyn się sumuje', () {
    var now = 1000000;
    ChangeLog log(String device) =>
        ChangeLog(HlcClock(device, wall: () => now), author: '$device@test.pl');
    final a = log('a'), b = log('b');
    final first = a.record('item', 'i', Doc({'name': 'P', 'price': 1}));
    now += 1000;
    b.add(first);
    final price = a.record('item', 'i', Doc({'name': 'P', 'price': 2}));
    now += 1000;
    final name = b.record('item', 'i', Doc({'name': 'Przewód', 'price': 1}));
    Doc move(int qty) => Doc({
      'item_id': 'i',
      'name': 'Przewód',
      'unit': 'm',
      'kind': 'issue',
      'qty': qty,
      'day': 1,
    });
    final all = [
      ...first,
      ...price,
      ...name,
      ...a.record('stock', 'r1', move(50000)),
      ...b.record('stock', 'r2', move(30000)),
    ];
    final merged = mergedRecords(all);
    expect(merged.single.rid, 'i');
    expect(merged.single.changes.map((c) => c.device).toSet(), {'a', 'b'});
    final taken = takenTogether(all).single;
    expect(taken.total, 80000);
    expect(taken.byDevice, {'a': 50000, 'b': 30000});
    // jedno urządzenie to nie „razem”
    expect(takenTogether([...a.record('stock', 'r3', move(1))]), isEmpty);
  });

  test('wersja programu trafia do historii raz', () {
    final settings = SettingsRepo(openDatabase(null));
    noteAppVersion(settings, now: DateTime(2026, 12, 29, 9, 5));
    noteAppVersion(settings);
    expect(appUpdates(settings), ['2026-12-29 09:05 · aplikacja $appVersion']);
  });

  test('nazwy kopii i lista zmian z wydania', () {
    expect(
      backupWords('testowa/dzienne/obwod-2026-12-29.tar.gz'),
      '29.12.2026 · dzienna · dane testowe',
    );
    expect(backupWords('co innego'), 'co innego');
    expect(
      backupWords('glowna/przed-wyczyszczeniem/obwod-2026-12-29-211500.tar.gz'),
      '29.12.2026 · sprzed czyszczenia',
    );
    expect(
      changesFor('# Z\n\n## 2.0.0\n\n- a\n- b\n\n## 1.0.0\n\n- c\n', '2.0.0'),
      ['a', 'b'],
    );
  });
}
