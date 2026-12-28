import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Seria jednakowych punktów. Odczyty zostają puste: wpisuje się tylko to, co
/// zmierzone.
Future<List<Circuit>?> askSeries(
  BuildContext context,
  Protocol p, {
  String floor = '',
  String room = '',
}) async {
  final v = await askFields(
    context,
    'Seria punktów',
    {
      'Ilość punktów': '',
      'Nazwa (dostaną kolejne numery)': 'Gniazdo',
      'Piętro / część budynku': floor,
      'Pomieszczenie': room,
      'Charakterystyka': 'B',
      'In [A]': '16',
      'RCD': '30 mA',
      'Obwód': '1-fazowy',
    },
    choices: {
      4: ['B', 'C', 'D'],
      6: ['brak', '10 mA', '30 mA', '100 mA', '300 mA'],
      7: ['1-fazowy', '3-fazowy'],
    },
    validate: (v) {
      final n = int.tryParse(v[0]);
      if (n == null || n < 1 || n > 100) return 'Ilość: od 1 do 100.';
      if (v[5].isNotEmpty && parseNumber(v[5]) == null) return 'Sprawdź In.';
      return null;
    },
  );
  if (v == null) return null;
  final name = v[1];
  final first = name.isEmpty ? 1 : nextNumber(p.circuits, name);
  final base = Circuit(
    floor: v[2],
    room: v[3],
    type: v[4],
    amps: parseNumber(v[5]),
    rcdMa: int.tryParse(v[6].split(' ').first),
    phases: v[7].startsWith('3') ? 3 : 1,
  );
  return [
    for (var i = 0; i < int.parse(v[0]); i++)
      base.blankCopy(name: name.isEmpty ? '' : '$name ${first + i}'),
  ];
}
