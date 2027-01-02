import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';

Circuit device() =>
    Circuit(id: 'd', rcdMa: 30, rcdType: 'A', noLoop: true, isoShared: true);

Circuit socket(String id, {String symbol = 'F1', bool shared = true}) =>
    Circuit(
      id: id,
      name: 'Gniazdo $id',
      symbol: symbol,
      amps: 16,
      zs: 0.5,
      isoShared: shared,
    );

void main() {
  test('dodany punkt bierze zabezpieczenie i różnicówkę obwodu', () {
    final all = [
      device(),
      socket('1', shared: false)
        ..rcdMa = 30
        ..rcdShared = true
        ..rcdFrom = 'd',
    ];
    final c = addPoint(all, all[1], zs: 0.8);
    expect(c.name, 'Gniazdo 2');
    expect((c.symbol, c.amps, c.rcdFrom, c.isoShared), ('F1', 16, 'd', true));
    expect(pointsOf(all, c), [all[1], c]);
    expect(c.zs, 0.8);
  });

  test('łączenie w jeden obwód nie gubi odczytów izolacji', () {
    final all = [
      socket('1', symbol: '', shared: false)..iso['L-PE'] = '>999',
      socket('2', symbol: 'F7', shared: false)
        ..amps = 10
        ..iso['L-PE'] = '500',
      socket('3', symbol: ''),
    ];
    joinBreaker(all, [all[1], all[2]], all[0]);
    expect(pointsOf(all, all[0]), hasLength(3));
    expect(all.map((c) => c.amps).toSet(), {16});
    expect(all.map((c) => c.iso['L-PE']), ['>999', '500', null]);
    expect(all.map((c) => c.isoShared), [false, false, true]);

    leaveBreaker(all, all[0]);
    expect(pointsOf(all, all[0]), [all[0]]);
    expect(pointsOf(all, all[1]), [all[1], all[2]]);
  });

  test('punkty za RCBO należą do jego obwodu', () {
    final all = [
      socket('1', shared: false)
        ..rcbo = true
        ..rcdMa = 30
        ..rcdTime = 20,
    ];
    final c = addPoint(all, all[0]);
    expect((c.testsRcd, c.rcbo, c.rcdFrom), (false, false, '1'));
    expect(pointsOf(all, all[0]), hasLength(2));
    expect(all.where(rcdOnly), isEmpty);
  });

  test('usunięcie i odejście punktu zostawia izolację w obwodzie', () {
    final all = [
      socket('1', shared: false)..iso['L-PE'] = '>999',
      socket('2'),
      socket('3'),
    ];
    handOver(all, all[0]);
    all.removeAt(0);
    expect((all[0].iso['L-PE'], all[0].isoShared), ('>999', false));
    final first = all[0];
    leaveBreaker(all, first);
    expect(first.iso, isEmpty);
    expect(all[1].iso['L-PE'], '>999');
  });

  test('obwód z pomiarów miernika nosi nazwę izolacji', () {
    final all = [
      Circuit(id: '2', name: 'Pomiar 1/2', zs: 0.87)..iso['L-PE'] = '>2000',
    ];
    prepareRcd(all);
    joinBreaker(all, [all[1]], all[0]);
    expect(breakerTitle(pointsOf(all, all[0])), 'F1 · Izolacja 1/2');
  });

  test('Zs i izolacja z komórki miernika się rozdzielają', () {
    final all = [
      for (final n in [4, 5])
        Circuit(id: '$n', name: 'Pomiar 1/$n', zs: 0.62, testVoltage: 500)
          ..iso['L-PE'] = '>2000',
    ];
    expect(prepareRcd(all), isTrue);
    expect(all.map((c) => c.name), [
      'Izolacja 1/4',
      'Pomiar 1/4',
      'Izolacja 1/5',
      'Pomiar 1/5',
    ]);
    expect(all.map(isoOnly), [true, false, true, false]);
    expect((all[1].zs, all[1].iso.length, all[1].isoShared), (0.62, 0, true));
    expect(prepareRcd(all), isFalse);

    all[1].amps = 16;
    joinBreaker(all, [all[1], all[3]], all[0]);
    expect(pointsOf(all, all[0]), hasLength(3));
    expect((all[0].amps, all[3].amps), (16, 16));
    expect(all[0].iso['L-PE'], '>2000');
  });

  testWidgets('trzy wpisy jednej różnicówki łączą się w jeden', (t) async {
    t.view
      ..physicalSize = const Size(1300, 1500)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Circuit rcd(String id) =>
        Circuit(id: id, rcdMa: 30, rcdType: 'A', noLoop: true, isoShared: true);
    final p = Protocol(
      circuits: [
        rcd('a')..rcdTrip = 24.4,
        rcd('b')..rcdTime = 19,
        rcd('c')..note = 'RCD przy 5×IΔn: 16 ms',
        socket('1', shared: false)
          ..rcdMa = 30
          ..rcdShared = true
          ..rcdFrom = 'c',
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    // przeciągnięcie jednej różnicówki na drugą, dwa razy
    for (var i = 0; i < 2; i++) {
      await t.drag(
        find.text('RCD2'),
        t.getCenter(find.text('RCD1')) - t.getCenter(find.text('RCD2')),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('To ta sama różnicówka: połącz'));
      await t.pumpAndSettle();
    }
    expect(p.circuits.map((c) => c.id), ['a', '1']);
    final one = p.circuits.first;
    expect((one.rcdTrip, one.rcdTime, one.rcdTime5), (24.4, 19, 16));
    expect(p.circuits.last.rcdFrom, 'a');
    await t.tap(find.text('Cofnij'));
    await t.pumpAndSettle();
    expect(p.circuits.map((c) => c.id), ['a', 'c', '1']);
    expect(t.takeException(), isNull);
  });

  for (final width in [390.0, 1300.0]) {
    testWidgets('jedna izolacja i wiele Zs w drzewie, $width', (t) async {
      t.view
        ..physicalSize = Size(width, 850)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppData(openDatabase(null), '.');
      final p = Protocol(circuits: [socket('1', shared: false), socket('2')]);
      await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
      await t.pumpAndSettle();
      expect(find.text('Obwód F1 · Gniazdo'), findsOneWidget);

      await t.tap(find.text('punkt'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Zs [Ω]'), '0,9');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Zs [Ω]'), '1,1');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(p.circuits.map((c) => c.zs), [0.5, 0.5, 0.9, 1.1]);
      expect(p.circuits.map((c) => c.symbol).toSet(), {'F1'});

      // zmiana w obwodzie dotyczy wszystkich punktów
      await t.tap(find.text('Obwód F1 · Gniazdo'));
      await t.pumpAndSettle();
      expect(find.text('Zs L-PE [Ω]'), findsNothing);
      await t.ensureVisible(find.widgetWithText(ChoiceChip, '10'));
      await t.tap(find.widgetWithText(ChoiceChip, '10'));
      await t.pumpAndSettle();
      expect(p.circuits.map((c) => c.amps).toSet(), {10});
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('panel obwodu: producent, model i puste pary izolacji', (
    t,
  ) async {
    t.view
      ..physicalSize = const Size(1300, 2200)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        socket('1', shared: false)..iso['L-PE'] = '>2000',
        socket('2'),
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    // wspólną izolację ocenia tylko nagłówek
    expect(find.textContaining('brak izolacji L-N, N-PE'), findsOneWidget);
    await t.tap(find.text('Obwód F1 · Gniazdo'));
    await t.pumpAndSettle();
    for (final label in ['Eaton', 'PL6', 'Uzupełnij puste: >2000']) {
      // bez ensureVisible: przewinęłoby też kroki protokołu
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(p.circuits.map((c) => (c.maker, c.breaker)).toSet(), {
      ('Eaton', 'PL6'),
    });
    expect(p.circuits.first.iso.values.toSet(), {'>2000'});
    expect(p.circuits.first.iso, hasLength(3));
    expect(t.takeException(), isNull);
  });

  testWidgets('nowa różnicówka i obwód są przewijane na ekran', (t) async {
    t.view
      ..physicalSize = const Size(1300, 700)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        for (var i = 1; i <= 40; i++)
          socket('$i', symbol: 'F$i', shared: false),
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    await t.tap(find.text('Różnicówka'));
    await t.pumpAndSettle();
    expect(find.text('RCD1').hitTestable(), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('„Szukaj punktu” przewija schemat, bez starego edytora', (
    t,
  ) async {
    t.view
      ..physicalSize = const Size(1300, 700)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        for (var i = 1; i <= 40; i++)
          socket('$i', symbol: 'F$i', shared: false),
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Pomoc i narzędzia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Szukaj punktu'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Gniazdo 40');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Gniazdo 40').last);
    await t.pumpAndSettle();
    expect(find.text('Zapisz'), findsNothing);
    expect(find.text('Charakterystyka'), findsOneWidget);
    expect(find.text('Gniazdo 40').hitTestable(), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('tylko braki, następny brak i zwijanie', (t) async {
    t.view
      ..physicalSize = const Size(1300, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Circuit full(String id, String symbol) =>
        socket(id, symbol: symbol, shared: false)
          ..iso.addAll({'L-N': '>999', 'L-PE': '>999', 'N-PE': '>999'});
    final p = Protocol(
      circuits: [
        full('1', 'F1'),
        full('2', 'F2'),
        socket('3', symbol: 'F2')..zs = null,
        socket('4', symbol: 'F3', shared: false),
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    expect(find.text('Tylko braki (2)'), findsOneWidget);
    await t.tap(find.text('Tylko braki (2)'));
    await t.pumpAndSettle();
    expect(find.text('Gniazdo 1'), findsNothing);
    expect(find.text('Gniazdo 3'), findsOneWidget);

    await t.tap(find.text('Następny brak'));
    await t.pumpAndSettle();
    expect(find.text('Punkt w obwodzie F2'), findsOneWidget);
    await t.tap(find.text('Następny brak'));
    await t.pumpAndSettle();
    expect(find.text('Wyłącznik'), findsOneWidget);

    await t.tap(find.text('Zwiń wszystko'));
    await t.pumpAndSettle();
    expect(find.text('Rozwiń wszystko'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('zabezpieczenie i producent dla zaznaczonych obwodów', (t) async {
    t.view
      ..physicalSize = const Size(1300, 1200)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        socket('1', shared: false),
        socket('2', symbol: 'F2', shared: false),
        socket('3', symbol: 'F2'),
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byType(Checkbox).at(i));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Zabezpieczenie i producent'));
    await t.pumpAndSettle();
    final sheet = find.text('Zaznaczone obwody: 2');
    expect(sheet, findsOneWidget);
    for (final label in ['C', 'Eaton', 'PL6', 'Ustaw']) {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }
    expect(
      p.circuits.map((c) => (c.type, c.amps, c.maker, c.breaker)).toSet(),
      {('C', 16.0, 'Eaton', 'PL6')},
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('obwód za różnicówką nie pyta, za którą stoi', (t) async {
    t.view
      ..physicalSize = const Size(1300, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        device(),
        socket('1', shared: false)
          ..rcdMa = 30
          ..rcdShared = true
          ..rcdFrom = 'd',
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    expect(find.textContaining('nie wiadomo, za którą'), findsNothing);
  });

  testWidgets('zwijanie różnicówki i panelu z boku', (t) async {
    t.view
      ..physicalSize = const Size(1300, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        device(),
        socket('1', shared: false)
          ..rcdMa = 30
          ..rcdShared = true
          ..rcdFrom = 'd'
          ..zs = null,
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    await t.tap(find.text('Gniazdo 1'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Zwiń panel'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Zwiń panel'), findsNothing);

    await t.tap(find.byTooltip('Zwiń różnicówkę'));
    await t.pumpAndSettle();
    expect(find.text('Gniazdo 1'), findsNothing);
    expect(find.textContaining('zwinięte · obwodów: 1'), findsOneWidget);
    await t.tap(find.text('Następny brak'));
    await t.pumpAndSettle();
    await t.tap(find.text('Następny brak'));
    await t.pumpAndSettle();
    expect(find.text('Gniazdo 1'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('odczyty wpisywane wprost na liście, Enter idzie niżej', (
    t,
  ) async {
    t.view
      ..physicalSize = const Size(1366, 768)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        socket('1', shared: false)..zs = null,
        socket('2', symbol: 'F2', shared: false)..zs = null,
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    final zs = find.widgetWithText(TextField, 'Zs');
    await t.tap(zs.first);
    await t.enterText(zs.first, '0,71');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    t.testTextInput.enterText('0,82');
    await t.pumpAndSettle();
    expect(p.circuits.map((c) => c.zs), [0.71, 0.82]);
    // izolacja: wpisana para, reszta jednym kliknięciem
    await t.enterText(
      find.widgetWithText(TextField, 'Riso: brak').first,
      '>999',
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Ten sam wynik w pozostałych parach'));
    await t.pumpAndSettle();
    expect(p.circuits.first.iso.values.toSet(), {'>999'});
    expect(p.circuits.first.iso.length, 3);
    expect(t.takeException(), isNull);
  });

  testWidgets('łączenie izolacji z punktami z listy', (t) async {
    t.view
      ..physicalSize = const Size(1366, 768)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final p = Protocol(
      circuits: [
        Circuit(
          id: 'i',
          name: 'Izolacja 2/1',
          noLoop: true,
          iso: {'L-PE': '>999'},
        ),
        socket('1')
          ..name = 'Pomiar 2/1'
          ..symbol = '',
      ],
    );
    final app = AppData(openDatabase(null), '.');
    await t.pumpWidget(MaterialApp(home: ProtocolEditor(app, p)));
    await t.pumpAndSettle();
    await t.tap(find.text('Połącz izolacje (1)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Połącz zaznaczone (1)'));
    await t.pumpAndSettle();
    expect(pointsOf(p.circuits, p.circuits.first), hasLength(2));
    expect(find.text('Połącz izolacje (1)'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
