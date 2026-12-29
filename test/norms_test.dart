import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('niezmieniony stary wykaz norm zastępuje aktualny, własny zostaje', () {
    final app = AppData(openDatabase(null), '.');
    app.settings.set('proto.seeded', '1');
    app.settings.set('proto.norms', olderDefaultNorms);
    expect(blankProtocol(app).norms, defaultNorms);
    app.settings.set('proto.norms', 'Moja lista');
    expect(blankProtocol(app).norms, 'Moja lista');
  });
}
