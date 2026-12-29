import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/rows.dart';

/// Pomiar, na który program nie ma własnej tabeli (np. wczytany z PE6):
/// rodzaj, wartości jako tekst i ocena wpisana przez człowieka.
class OtherRow extends MeasureRow {
  OtherRow(Protocol p, String id) : super(p, 'other', id);

  @override
  Verdict get verdict => switch (get('ocena')) {
    'C' => Verdict.ok,
    'NC' => Verdict.fail,
    _ => Verdict.incomplete,
  };
}

List<OtherRow> otherRows(Protocol p) => [
  for (final id in rowIds(p, 'other')) OtherRow(p, id),
];

OtherRow addOtherRow(Protocol p, String id) =>
    OtherRow(p, id)..set('n', nextOrder(p, 'other'));
