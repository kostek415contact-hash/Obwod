import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/rows.dart';

/// Układ żył i odpowiadające mu pomiary.
const cableCores = {
  '3': '3 żyły (L, N, PE)',
  '4': '4 żyły (3L, PEN)',
  '5': '5 żył (3L, N, PE)',
};

class CableRow extends MeasureRow {
  CableRow(Protocol p, String id) : super(p, 'cables', id);

  List<String> get pairs => switch (get('zyly')) {
    '3' => isolationPairs(1, 'TN-S'),
    '4' => isolationPairs(3, 'TN-C'),
    _ => isolationPairs(3, 'TN-S'),
  };

  @override
  Verdict get verdict {
    final required = parseNumber(get('ra'));
    final values = [for (final pair in pairs) parseInsulation(get(pair))];
    if (required != null && values.nonNulls.any((v) => v < required)) {
      return Verdict.fail;
    }
    return required == null || values.contains(null)
        ? Verdict.incomplete
        : Verdict.ok;
  }

  /// Najsłabszy z wpisanych wyników.
  String get weakest {
    String result = '';
    double? low;
    for (final pair in pairs) {
      final v = parseInsulation(get(pair));
      if (v != null && (low == null || v < low)) {
        low = v;
        result = '${get(pair)} ($pair)';
      }
    }
    return result;
  }
}

List<CableRow> cableRows(Protocol p) => [
  for (final id in rowIds(p, 'cables')) CableRow(p, id),
];

/// Nowy kabel: żyły, napięcie, typ i wymaganie jak w poprzednim, odczyty puste.
/// Domyślne 1 MΩ to minimum z PN-HD 60364-6, tablica 6.1.
CableRow addCableRow(Protocol p, String id) {
  final last = cableRows(p).lastOrNull;
  return CableRow(p, id)
    ..set('n', nextOrder(p, 'cables'))
    ..set('typ', last?.get('typ') ?? '')
    ..set('zyly', last?.get('zyly') ?? '5')
    ..set('u', last?.get('u') ?? '1000')
    ..set('ra', last?.get('ra') ?? '1');
}
