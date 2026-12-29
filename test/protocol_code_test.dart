import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/code.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('kod protokołu: czytelny opis i powrót do tego samego protokołu', () {
    final p = Protocol(id: 'abc123', number: '7/2026', nextDate: '12.2031');
    final code = protocolCode(p, date: '29.12.2026');
    expect(code, contains('Następne badanie: 12.2031'));
    expect(protocolIdFrom(code), 'abc123');
    // czytnik USB potrafi zamienić nowe linie na spacje
    expect(protocolIdFrom(code.replaceAll('\n', ' ')), 'abc123');
    expect(protocolIdFrom('5901234567890'), isNull);
    expect(protocolIdFrom('obwod-protokol:'), isNull);
  });
}
