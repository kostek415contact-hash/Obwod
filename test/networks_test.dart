import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';

void main() {
  Circuit point(String name, {String network = ''}) =>
      Circuit(name: name, amps: 16, rcdMa: 30, zs: 40, network: network);

  test('ten sam obiekt może mieć kilka układów sieci', () {
    final p = Protocol(network: 'TN-S')
      ..circuits.addAll([point('A'), point('B', network: 'TT')]);
    expect(p.usedNetworks, ['TN-S', 'TT']);
    // 40 Ω: za dużo dla B16 w TN-S, dobre w TT z RCD 30 mA
    expect(p.assessCircuit(p.circuits[0]).loop, Verdict.fail);
    expect(p.assessCircuit(p.circuits[1]).loop, Verdict.ok);
  });

  test('układ punktu zapisuje się tylko, gdy jest podany', () {
    expect(point('A').toJson(), isNot(contains('network')));
    final b = point('B', network: 'TT');
    expect(Circuit.fromJson(b.toJson(), b.id).network, 'TT');
    expect(b.blankCopy(name: 'C').network, 'TT');
  });

  test('PDF z dwoma układami', () async {
    final p = Protocol(number: '1')
      ..circuits.addAll([point('A'), point('B', network: 'TT')]);
    ByteData font(String name) =>
        File('assets/fonts/$name').readAsBytesSync().buffer.asByteData();
    final pdf = await buildProtocolPdf(
      protocol: p,
      client: null,
      setting: (_) => '',
      regular: font('DejaVuSans.ttf'),
      bold: font('DejaVuSans-Bold.ttf'),
    );
    expect(pdf.length, greaterThan(10000));
    if (Platform.environment['PDF_OUT'] case final dir?) {
      File('$dir/sieci.pdf').writeAsBytesSync(pdf);
    }
  });

  test('dane do protokołów trafiają do nowego protokołu', () {
    final app = AppData(openDatabase(null), '.');
    app.settings.set('proto.meter', 'Miernik X');
    app.settings.set('proto.meterSerial', '123');
    app.settings.set('proto.inspector', 'Jan Testowy');
    final p = blankProtocol(app);
    expect(
      [p.meter, p.text('meterSerial'), p.inspector],
      ['Miernik X', '123', 'Jan Testowy'],
    );
    p.inspector = 'Ktoś inny';
    expect(differsFromData(app, p), isTrue);
    applyProtocolData(app, p);
    expect(p.inspector, 'Jan Testowy');
    expect(differsFromData(app, p), isFalse);
  });

  test('izolacji jest tyle, ile bezpieczników', () {
    Circuit at(String symbol, {bool shared = false}) =>
        Circuit(symbol: symbol, amps: 16, isoShared: shared);
    final all = [at('F1'), at('F1'), at('F2', shared: true), at('F1')];
    balanceInsulation(all);
    expect([for (final c in all) c.isoShared], [false, true, false, true]);

    // zmiana oznaczenia daje nowy pomiar
    all[1].symbol = 'F3';
    balanceInsulation(all);
    expect(all.where((c) => !c.isoShared).length, 3);

    // odczyt zostaje, a ręczny wybór przenosi pusty pomiar
    all[3].iso['L-N'] = '500';
    balanceInsulation(all);
    expect([all[0].isoShared, all[3].isoShared], [true, false]);
    final two = [at('F1'), at('F1', shared: true)];
    measureInsulation(two, two[1], true);
    expect([two[0].isoShared, two[1].isoShared], [true, false]);
  });
}
