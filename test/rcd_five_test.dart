import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('sam czas przy 5×IΔn nie znika z punktu RCD', () {
    final c = Circuit(id: 'a', name: 'x', rcdMa: 30)
      ..note = 'RCD przy 5×IΔn: 16 ms';
    expect(c.rcdTime5, 16);
    expect(c.rcdTimeText, '16 (5×)');
    c.rcdTime = 24;
    // oba pomiary trafiają na listę i wydruk
    expect(c.rcdTimeText, '24 / 16 (5×)');
  });
}
