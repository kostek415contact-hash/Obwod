import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/purchases/data/name_fix.dart';

void main() {
  test('słowa przekręcone przez skaner wracają do słownika', () {
    expect(fixName('KONEKIOR NASUMKA 6,3', []), 'KONEKTOR NASUWKA 6,3');
    expect(fixName('NASUAKA KONCONKA', []), 'NASUWKA KOŃCÓWKA');
    // wyblakły lewy brzeg
    expect(fixName('NEKIOR 6,3', []), 'KONEKTOR 6,3');
  });

  test('nie zgaduje wymiarów, symboli ani obcych słów', () {
    expect(fixName('YDYP 3X2,5 B16 HAGER', []), 'YDYP 3X2,5 B16 HAGER');
    expect(fixName('MALINA ZX', []), 'MALINA ZX');
  });

  test('korzysta z nazw z cennika', () {
    expect(fixName('LEGRANO', ['Gniazdo Legrand']), 'LEGRANO');
    expect(fixName('NILOE SIEP', ['Ramka Niloe Step']), 'NILOE STEP');
  });
}
