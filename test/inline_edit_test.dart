import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/bulk.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';

void main() {
  test('punkt dopisany w tabeli bierze ustawienia poprzedniego', () {
    final all = [
      Circuit(name: 'Gniazdo 1', room: 'Kuchnia', type: 'C', rcdMa: 30),
    ];
    final next = nextPoint(all, room: 'Kuchnia', name: 'Gniazdo');
    expect((next.name, next.type, next.rcdMa), ('Gniazdo 2', 'C', 30));
    expect((next.isoShared, next.rcdShared), (true, true));
    // w nowym pomieszczeniu to osobny obwód
    final other = nextPoint(all, room: 'Salon', name: 'Lampa');
    expect(
      (other.name, other.isoShared, other.room),
      ('Lampa', false, 'Salon'),
    );
  });

  Future<Protocol> open(WidgetTester t, [Protocol? given]) async {
    t.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    final p =
        given ??
        Protocol(
          circuits: [
            Circuit(name: 'Gniazdo 1', room: 'Kuchnia', amps: 16),
            Circuit(name: 'Lampa', room: 'Salon', amps: 10),
          ],
        );
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    return p;
  }

  test('badania RCD są numerowane, obwód wskazuje swoje', () {
    Circuit at(String id, {bool noLoop = false, bool shared = false}) =>
        Circuit(id: id, name: id, rcdMa: 30)
          ..rcdType = 'A'
          ..noLoop = noLoop
          ..rcdShared = shared;
    final p = Protocol(id: 'p')
      ..circuits.addAll([
        at('t1', noLoop: true),
        at('a', shared: true),
        at('t2', noLoop: true),
        at('b', shared: true),
      ]);
    expect(
      [for (final c in p.circuits) rcdCell(p, c)],
      ['RCD1: 30 mA A', 'za RCD1', 'RCD2: 30 mA A', 'za RCD2'],
    );
  });

  testWidgets('pusty protokół podpowiada, od czego zacząć', (t) async {
    await open(t, Protocol());
    // pusty protokół otwiera się na danych
    await t.tap(find.text('Pomiary').first);
    await t.pumpAndSettle();
    expect(find.text('Dodaj punkty'), findsOneWidget);
    await t.tap(find.text('Wczytaj punkty'));
    await t.pumpAndSettle();
    expect(find.text('Z MPI-520 (.val6)'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('kilka wyłączników pod jedną różnicówką i przełączanie między nimi', () {
    Circuit at(String id) => Circuit(id: id, name: id, amps: 16);
    Circuit tested(String id) => at(id)
      ..rcdMa = 30
      ..rcdType = 'A'
      ..noLoop = true;
    final p = Protocol(id: 'p')
      ..circuits.addAll([tested('t1'), tested('t2'), at('a'), at('b')]);
    final [t1, t2, a, b] = p.circuits;
    linkRcd(a, t1);
    linkRcd(b, t1);
    expect([rcdCell(p, a), rcdCell(p, b)], ['za RCD1', 'za RCD1']);
    linkRcd(b, t2);
    expect(rcdCell(p, b), 'za RCD2');
    expect(Circuit.fromJson(b.toJson()).rcdFrom, 't2');
    unlinkRcd(a);
    expect(rcdCell(p, a), 'brak');
    // po usunięciu różnicówki obwody czekają na przypisanie
    linkRcd(a, t2);
    removePoints(p, [t2]);
    expect([a.hasRcd, b.hasRcd], [false, false]);
  });

  test('badanie RCD nie przejmuje izolacji usuniętych punktów', () {
    final p = Protocol(id: 'p')
      ..circuits.addAll([
        Circuit(id: 'a', name: 'a'),
        Circuit(id: 't', name: 't', rcdMa: 30)
          ..noLoop = true
          ..isoShared = true,
      ]);
    final t = p.circuits.last;
    removePoints(p, [p.circuits.first]);
    expect(t.isoShared, isTrue);
    // także już tak zapisany wiersz nie żąda izolacji
    t
      ..isoShared = false
      ..rcdTime = 19
      ..rcdTrip = 24;
    expect(p.assessCircuit(t).insulation, isNull);
  });
}

/// Opis różnicówki przy punkcie, do porównywania w testach.
String rcdCell(Protocol p, Circuit c) {
  if (!c.hasRcd) return 'brak';
  final numbers = rcdNumbers(p.circuits);
  if (c.testsRcd) return 'RCD${numbers[c.id]}: ${c.rcdMa} mA ${c.rcdType}';
  final source = rcdSource(p.circuits, c);
  return source == null
      ? '${c.rcdMa} mA ${c.rcdType}'
      : 'za RCD${numbers[source.id]}';
}
