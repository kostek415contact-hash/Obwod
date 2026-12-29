import 'package:flutter/material.dart';

import 'package:obwod/core/ui/ask_fields.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/boards/data/device.dart' show makers;
import 'package:obwod/modules/protocols/data/products.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/series_screen.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';

/// Seria jednakowych punktów. Odczyty zostają puste: wpisuje się tylko to, co
/// zmierzone.
Future<List<Circuit>?> askSeries(
  BuildContext context,
  Protocol p, {
  String floor = '',
  String room = '',
  Map<String, double> own = const {},
  List<(String, VoidCallback)> others = const [],
}) async {
  final types = [
    ...protectionTypes.keys.where((t) => t != 'inne'),
    ...own.keys,
  ];
  // domyślnie układ ostatniego punktu w tym miejscu
  final last =
      p.circuits.where((c) => c.level == floor && c.room == room).lastOrNull ??
      p.circuits.lastOrNull;
  final fields = <String, String>{
    'Ilość punktów': '',
    'Nazwa (dostaną kolejne numery)': 'Gniazdo',
    'Piętro / część budynku': (Circuit()..level = floor).floor,
    'Pomieszczenie': room,
    'Charakterystyka': 'B',
    'In [A]': '16',
    'RCD': '30 mA',
    'Typ RCD': 'AC',
    'Ilość RCD do zbadania': '1',
    'Ilość obwodów (pomiary izolacji)': '1',
    'Obwód': '1-fazowy',
    'Układ sieci': last == null ? p.network : p.networkOf(last),
    'Producent zabezpieczenia': last?.maker ?? '',
    'Model zabezpieczenia': last?.breaker ?? '',
    'Producent RCD': last?.rcdMaker ?? '',
    'Model RCD': last?.rcdModel ?? '',
    'Budynek (puste: jeden)': (Circuit()..level = floor).building,
  };
  final choices = <int, List<String>>{
    4: types,
    6: ['brak', '10 mA', '30 mA', '100 mA', '300 mA'],
    7: ['AC', 'A', 'F', 'B', 'B+'],
    10: ['1-fazowy', '3-fazowy'],
    11: networks,
  };
  final picks = <int, List<String>>{
    0: ['2', '4', '6', '8', '10'],
    1: ['Gniazdo', 'Oświetlenie', 'Płyta', 'Piekarnik', 'Pralka'],
    2: {
      for (final c in p.circuits) c.floor,
      'Parter',
      '1 piętro',
    }.where((s) => s.isNotEmpty).toList(),
    3: {
      for (final c in p.circuits) c.room,
      'Kuchnia', 'Salon', 'Łazienka', 'Pokój', 'Korytarz', 'Garaż', //
    }.where((s) => s.isNotEmpty).toList(),
    5: ['6', '10', '16', '20', '25', '32', '40', '50', '63'],
    8: ['0', '1', '2'],
    9: ['1', '2', '3', '4'],
    16: {
      for (final c in p.circuits) c.building,
      'Dom',
      'Garaż',
      'Budynek gospodarczy',
    }.where((s) => s.isNotEmpty).toList(),
    12: makers,
    14: makers,
  };
  // modele: popularne serie producenta i te, które już są w protokole
  List<String> models(
    Map<String, List<String>> known,
    String maker,
    Iterable<(String, String)> used,
  ) => {
    ...?known[maker],
    for (final (m, model) in used)
      if (maker.isEmpty || m == maker) model,
  }.where((s) => s.isNotEmpty).toList();
  final dependent = <int, DependentPicks>{
    13: (
      12,
      (maker) => models(breakerModels, maker, [
        for (final c in p.circuits) (c.maker, c.breaker),
      ]),
    ),
    15: (
      14,
      (maker) => models(rcdModels, maker, [
        for (final c in p.circuits) (c.rcdMaker, c.rcdModel),
      ]),
    ),
  };
  String? validate(List<String> v) {
    final n = int.tryParse(v[0]);
    if (n == null || n < 1 || n > 100) return 'Ilość: od 1 do 100.';
    if (v[5].isNotEmpty && parseNumber(v[5]) == null) return 'Sprawdź In.';
    final rcds = int.tryParse(v[8]);
    if (v[6] != 'brak' && (rcds == null || rcds < 0 || rcds > n)) {
      return 'Ilość RCD: od 0 do $n.';
    }
    final circuits = int.tryParse(v[9]);
    if (circuits == null || circuits < 0 || circuits > n) {
      return 'Ilość obwodów: od 0 do $n.';
    }
    return null;
  }

  ;

  List<Circuit> build(List<String> v) {
    final name = v[1];
    final first = name.isEmpty ? 1 : nextNumber(p.circuits, name);
    final base = Circuit(
      floor: v[2],
      building: v[16],
      room: v[3],
      type: v[4],
      amps: parseNumber(v[5]),
      ia: own[v[4]],
      rcdMa: int.tryParse(v[6].split(' ').first),
      rcdType: v[7],
      phases: v[10].startsWith('3') ? 3 : 1,
      network: v[11],
      maker: v[12],
      breaker: v[13],
      rcdMaker: v[14],
      rcdModel: v[15],
    );
    final count = int.parse(v[0]);
    final rcds = base.hasRcd ? int.parse(v[8]) : 0;
    // punkty dzielą się po równo, pomiar przy pierwszym z każdej części
    Set<int> starts(int parts) => {
      for (var r = 0; r < parts; r++) r * count ~/ parts,
    };
    final circuits = int.parse(v[9]);
    final tested = starts(rcds), measured = starts(circuits);
    // oznaczenia nowych obwodów: F3, F4… po już użytych
    final free = int.parse(nextSymbol(p.circuits).substring(1));
    var circuit = -1;
    return [
      for (var i = 0; i < count; i++)
        () {
          if (measured.contains(i)) circuit++;
          return base.blankCopy(
              name: name.isEmpty ? '' : '$name ${first + i}',
              symbol: circuit < 0 ? '' : 'F${free + circuit}',
            )
            ..rcdShared = base.hasRcd && !tested.contains(i)
            ..isoShared = !measured.contains(i);
        }(),
    ];
  }

  // na komputerze cały ekran z podglądem tego, co powstanie
  if (MediaQuery.sizeOf(context).width >= railFrom) {
    return Navigator.push<List<Circuit>>(
      context,
      MaterialPageRoute(
        builder: (_) => SeriesScreen(
          others: others,
          labels: fields.keys.toList(),
          initial: fields.values.toList(),
          choices: choices,
          picks: picks,
          dependent: dependent,
          validate: validate,
          build: build,
        ),
      ),
    );
  }
  final v = await askFields(
    context,
    'Seria punktów',
    fields,
    choices: choices,
    picks: picks,
    dependent: dependent,
    validate: validate,
  );
  return v == null ? null : build(v);
}
