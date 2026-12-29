import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';

/// Po czyszczeniu serwera czyszczą się tylko urządzenia, które już z nim
/// synchronizowały. Zwykłe przywrócenie z kopii niczego nie usuwa.
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('znak'));
  tearDown(() => dir.deleteSync(recursive: true));

  for (final (name, joined, epoch, left) in [
    ('po czyszczeniu', '1', 'w-1-2', 0),
    ('nowe urządzenie zachowuje swoje', '', 'w-1-2', 1),
    ('przywrócenie z kopii', '1', '123-4', 1),
  ]) {
    test(name, () {
      final app = AppData(openDatabase(null), dir.path);
      app.clients.save(Client(name: 'Jan Testowy'));
      app.settings.set('crdt.joined', joined);
      app.sync.remember({
        'token': 't',
        'record': {'role': 'owner', 'epoch': epoch},
      });
      expect(app.clients.all(), hasLength(left));
      expect(app.sync.loggedIn, isTrue);
    });
  }
}
