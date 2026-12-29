import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/boards/data/board.dart';
import 'package:obwod/modules/boards/data/marking.dart';
import 'package:obwod/modules/boards/ui/board_scan_screen.dart';

void main() {
  test('oznaczenia z czoła aparatu', () {
    final mcb = readMarking(['EATON', 'CLS6', 'B16', '230/400V', '6000']);
    expect(
      (mcb.kind, mcb.curve, mcb.amps, mcb.maker, mcb.model),
      ('mcb', 'B', 16, 'Eaton', 'CLS6'),
    );
    final rcd = readMarking(['Hager', 'CDA440D', 'In 40A', 'IΔn 0,03 A']);
    expect(
      (rcd.kind, rcd.amps, rcd.rcdMa, rcd.maker),
      ('rcd', 40, 30, 'Hager'),
    );
    // typ bez napisu „typ” zostaje pusty
    expect(rcd.rcdType, isNull);
    final rcbo = readMarking(['Legrand', 'DX3', 'C 20', '30mA', 'typ A']);
    expect(
      (rcbo.kind, rcbo.curve, rcbo.amps, rcbo.rcdMa, rcbo.rcdType),
      ('rcbo', 'C', 20, 30, 'A'),
    );
    final spd = readMarking(['ETI', 'T1 T2', 'Uc 275V', 'Imax 40kA']);
    expect((spd.kind, spd.spdClass, spd.amps), ('spd', 'T1+T2', null));
    expect(readMarking(['B I6']).amps, 16);
    expect(readMarking(['230V~ 6000', 'IEC/EN 60898']).isEmpty, isTrue);
    expect(readMarking(['nr 12B45']).amps, isNull);
  });

  test('pojedynczy błędny odczyt nie wygrywa', () {
    final votes = MarkingVotes();
    votes.add(readMarking(['B16']));
    expect(votes.result.amps, isNull);
    votes.add(readMarking(['C10']));
    votes.add(readMarking(['B16']));
    expect((votes.result.curve, votes.result.amps), ('B', 16));
  });

  testWidgets('dodawanie po kolei, cofanie i nowy rząd', (t) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final board = Board(clientId: 'c', name: 'RG');
    await t.pumpWidget(
      MaterialApp(
        home: BoardScanScreen(board, camera: false, onChange: (f) => f()),
      ),
    );
    final state = t.state<BoardScanScreenState>(find.byType(BoardScanScreen));
    Future<void> show(List<String> lines) async {
      state
        ..read(lines)
        ..read(lines);
      await t.pump();
    }

    await show(['Hager', 'CDA', '40A', '30mA']);
    await t.tap(find.text('Dodaj aparat'));
    await t.pump();
    await show(['Hager', 'B16']);
    await t.tap(find.text('Dodaj aparat'));
    await t.pump();
    expect(board.devices.map((d) => d.kind), ['rcd', 'mcb']);
    // obwód trafia za różnicówkę przed nim
    expect(board.devices[1].rcdId, board.devices[0].id);
    expect(board.devices[0].rcdType, isEmpty);
    await t.tap(find.text('Następny rząd'));
    await t.pump();
    expect((board.rows, state.row), (2, 1));
    await t.tap(find.text('Cofnij'));
    await t.pump();
    expect(board.devices, hasLength(1));
    expect(t.takeException(), isNull);
  });
}
