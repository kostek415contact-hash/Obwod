import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';

void main() {
  test('skrócony protokół powstaje i jest krótszy od pełnego', () async {
    font(String f) =>
        File('assets/fonts/$f').readAsBytesSync().buffer.asByteData();
    final p = Protocol(
      number: '1/12/2026',
      title: 'Przykład',
      circuits: [
        for (var i = 1; i <= 12; i++)
          Circuit(
            name: 'Gniazdo $i',
            room: i < 7 ? 'Kuchnia' : 'Salon',
            amps: 16,
            zs: .5,
          )..iso['L-PE'] = '>999',
      ],
    );
    Future<int> pages(bool short) async {
      final pdf = await buildProtocolPdf(
        protocol: p,
        client: null,
        setting: (_) => '',
        regular: font('DejaVuSans.ttf'),
        bold: font('DejaVuSans-Bold.ttf'),
        short: short,
      );
      if (Platform.environment['PDF_OUT'] case final dir?) {
        File('$dir/skrot-$short.pdf').writeAsBytesSync(pdf);
      }
      return RegExp(r'/Type\s*/Page\b')
          .allMatches(String.fromCharCodes(pdf))
          .length;
    }

    final full = await pages(false), short = await pages(true);
    expect(short, inInclusiveRange(2, 5));
    expect(short, lessThan(full));
  });
}
