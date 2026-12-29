import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/sync/data/table_versions.dart';

/// Synchronizacja pomija nieruszone tabele. Żadna edycja nie może przez to
/// zniknąć.
void main() {
  late AppData app;
  setUp(() {
    app = AppData(openDatabase(null), '.');
    app.settings.set('crdt.joined', '1');
    app.sync.capture();
  });

  test('bez zmian nie ma nic do zapisania', () {
    expect(app.sync.capture(), 0);
    expect(app.sync.capture(), 0);
  });

  test('dodanie, poprawka i usunięcie są zauważone', () {
    final c = Client(name: 'Jan Przykładowy');
    app.clients.save(c);
    expect(app.sync.capture(), greaterThan(0));
    expect(app.sync.capture(), 0);
    app.clients.save(c..phone = '500 000 000');
    expect(app.sync.capture(), 1);
    app.clients.delete(c.id);
    expect(app.sync.capture(), greaterThan(0));
    expect(app.sync.capture(), 0);
  });

  test('sama pozycja wyceny też', () {
    final q = Quote(title: 'Kuchnia');
    app.quotes.save(q);
    app.sync.capture();
    q.lines.add(
      QuoteLine(
        kind: ItemKind.values.first,
        name: 'Gniazdo',
        unit: 'szt.',
        price: 4500,
      ),
    );
    app.quotes.save(q);
    expect(app.sync.capture(), greaterThan(0));
  });

  test('zmiana jednego rodzaju nie rusza licznika innych', () {
    final before = kindVersion(app.db, 'protocol');
    app.clients.save(Client(name: 'Ktoś'));
    expect(kindVersion(app.db, 'protocol'), before);
    expect(kindVersion(app.db, 'client'), greaterThan(0));
  });
}
