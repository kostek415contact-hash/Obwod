import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/server/data/local_server.dart';

/// Zawsze 248: base64Url takich bajtów zaczyna się od „-”.
class _Dash implements Random {
  @override
  int nextInt(int max) => 248;
  @override
  bool nextBool() => true;
  @override
  double nextDouble() => 0;
}

void main() {
  test('hasło administratora nie wygląda jak opcja programu', () {
    expect(adminPassword(_Dash()), startsWith('P-'));
    expect(adminPassword(Random(1)).length, greaterThanOrEqualTo(40));
  });
}
