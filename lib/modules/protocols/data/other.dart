import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/rows.dart';

/// Pomiar, na który program nie ma własnej tabeli (np. wczytany z PE6):
/// rodzaj, wartości jako tekst i ocena wpisana przez człowieka.
class OtherRow extends MeasureRow {
  OtherRow(Protocol p, String id) : super(p, 'other', id);

  /// Wartości zapisane jako „nazwa: wartość; …”, rozbite na pary.
  List<(String, String)> get values => [
    for (final part in get('wartosci').split(';'))
      if (part.trim().isNotEmpty)
        switch (part.indexOf(':')) {
          -1 => ('', part.trim()),
          final i => (
            part.substring(0, i).trim(),
            part.substring(i + 1).trim(),
          ),
        },
  ];

  void setValues(List<(String, String)> list) => set(
    'wartosci',
    [
      for (final (label, value) in list)
        // średnik rozdziela pary, więc nie może siedzieć w środku
        label.isEmpty
            ? value.replaceAll(';', ',')
            : '$label: ${value.replaceAll(';', ',')}',
    ].where((s) => s.isNotEmpty).join('; '),
  );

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
