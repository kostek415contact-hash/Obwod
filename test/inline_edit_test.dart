import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/bulk.dart';
import 'package:obwod/modules/protocols/ui/point_panel.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';

import 'support/table_view.dart';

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

  Future<Protocol> open(WidgetTester t, double width, [Protocol? given]) async {
    t.view
      ..physicalSize = Size(width, 900)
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
    await showTable(t);
    return p;
  }

  final field = find.descendant(
    of: find.byKey(const ValueKey('nowy-punkt')),
    matching: find.byType(TextField),
  );

  for (final width in [360.0, 1400.0]) {
    testWidgets('nazwa i Enter dopisują punkt, ${width.toInt()}', (t) async {
      final p = await open(t, width);
      await t.scrollUntilVisible(
        field,
        100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last,
      );
      for (final name in ['Lampa', 'Gniazdo']) {
        await t.enterText(field, name);
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
      }
      expect(p.circuits.map((c) => (c.name, c.room)).skip(2), [
        ('Lampa 1', 'Salon'),
        ('Gniazdo 2', 'Salon'),
      ]);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('wyłącznik i różnicówka mają osobne okienka', (t) async {
    final p = await open(t, 1400);
    await t.tap(find.text('B16').first);
    await t.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, '30'), findsNothing);
    await t.tap(find.widgetWithText(ChoiceChip, '25'));
    await t.tap(find.text('Gotowe'));
    await t.pumpAndSettle();
    final c = p.circuits.first;
    expect(find.text('B25'), findsOneWidget);
    await t.tap(find.text(rcdCell(p, c)).first);
    await t.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, '25'), findsNothing);
    await t.tap(find.widgetWithText(ChoiceChip, '30'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, 'A'));
    await t.pumpAndSettle();
    await t.tap(find.text('Gotowe'));
    await t.pumpAndSettle();
    expect((c.amps, c.rcdMa, c.rcdType), (25, 30, 'A'));
    expect(find.text(rcdCell(p, c)), findsWidgets);
    expect(t.takeException(), isNull);
  });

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

  testWidgets('„punkt tutaj” i menu pod prawym przyciskiem', (t) async {
    final p = await open(t, 1400);
    await t.tap(find.text('punkt tutaj').first);
    await t.pumpAndSettle();
    await t.enterText(field, 'Płyta');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect((p.circuits.last.name, p.circuits.last.room), ('Płyta', 'Kuchnia'));
    await t.tap(
      find.widgetWithText(TextField, 'Płyta'),
      buttons: 2,
      warnIfMissed: false,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Połącz z wierszem wyżej'));
    await t.pumpAndSettle();
    expect(p.circuits.map((c) => c.name), ['Gniazdo 1', 'Lampa']);
    expect(t.takeException(), isNull);
  });

  testWidgets('pusty protokół podpowiada, od czego zacząć', (t) async {
    await open(t, 1400, Protocol());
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

  testWidgets('w „Wszystkie pola” wybiera się różnicówkę obwodu', (t) async {
    Circuit tested(String id) => Circuit(id: id, name: id, rcdMa: 30)
      ..rcdType = 'A'
      ..noLoop = true
      ..isoShared = true;
    final given = Protocol(
      circuits: [
        tested('t1'),
        tested('t2'),
        Circuit(id: 'a', name: 'Gniazdo', amps: 16),
      ],
    );
    final p = await open(t, 1500, given);
    linkRcd(p.circuits.last, p.circuits.first);
    await t.tap(find.byTooltip('Więcej o punkcie').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Wszystkie pola'));
    await t.pumpAndSettle();
    expect(find.text('Różnicówka (RCD)'), findsOneWidget);
    await t.ensureVisible(find.text('RCD2: 30 mA A · t2'));
    await t.tap(find.text('RCD2: 30 mA A · t2'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(p.circuits.last.rcdFrom, 't2');
    expect(find.text('za RCD2'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
