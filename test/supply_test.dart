import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/supply_hints.dart';
import 'package:obwod/modules/protocols/ui/surveys.dart';

void main() {
  test('podpowiedzi z punktów i z poprzedniego badania, bez Ze i Icc', () {
    final old = Protocol(
      clientId: 'k',
      createdAt: 1,
      forms: {
        'supply': '1',
        'supply.in': '25',
        'supply.ze': '0,3',
        'supply.icc': '1,2',
      },
    );
    final p = Protocol(
      clientId: 'k',
      createdAt: 2,
      circuits: [Circuit(name: 'Płyta', phases: 3)],
    );
    final hints = supplyHints(p, [old]);
    expect(hints['in']!.value, '25');
    expect(hints['zyly']!.value, 'AC 3-faz. 4-przew. (LLLN)');
    expect(hints['u']!.value, '400/230');
    expect(hints['f']!.value, '50');
    expect(hints.keys, isNot(contains('ze')));
    expect(hints.keys, isNot(contains('icc')));
    expect(
      supplyHints(Protocol(network: 'TT'), [])['uziom']!.value,
      'uziom odbiorcy',
    );
  });

  testWidgets('jeden przycisk wpisuje tylko puste pola', (t) async {
    t.view.physicalSize = const Size(1920, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(forms: {'supply': '1', 'supply.f': '60'});
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SurveysTab(p, change: (f) => f(), inspection: false),
        ),
      ),
    );
    expect(find.textContaining('Skąd instalacja ma uziemienie'), findsOne);
    await t.tap(find.textContaining('Wpisz podpowiedzi do pustych pól'));
    await t.pumpAndSettle();
    expect(p.forms['supply.uziom'], isNotNull);
    expect(p.forms['supply.f'], '60');
    expect(p.forms['supply.ze'], isNull);
    expect(t.takeException(), isNull);
  });
}
