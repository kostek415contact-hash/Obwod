import 'package:obwod/modules/protocols/data/protocols.dart';

/// Brak w protokole: opis i punkt, którego dotyczy (null: dane protokołu).
typedef Gap = ({String text, Circuit? circuit});

/// Co warto uzupełnić przed wydrukiem.
List<Gap> gaps(Protocol p) {
  Gap data(String text) => (text: text, circuit: null);
  return [
    if (p.clientId == null && p.place.isEmpty) data('Brak klienta i adresu'),
    if (p.inspector.isEmpty) data('Brak osoby wykonującej pomiary'),
    if (p.text('meterSerial').isEmpty) data('Brak numeru seryjnego przyrządu'),
    if (p.nextDate.isEmpty) data('Brak daty następnego badania'),
    if (p.circuits.isEmpty) data('Brak punktów pomiarowych'),
    for (final m in missingShared(p.circuits)) data(m),
    for (final (i, c) in p.ordered.indexed)
      if (missingReadings(p, c) case final missing when missing.isNotEmpty)
        (
          text: 'Punkt ${i + 1} ${c.name}: brak ${missing.join(', ')}',
          circuit: c,
        ),
  ];
}

List<String> missingReadings(Protocol p, Circuit c) {
  final a = p.assessCircuit(c);
  return [
    if (a.loop == Verdict.incomplete) c.zs == null ? 'Zs' : 'zabezpieczenia',
    if (a.insulation == Verdict.incomplete) 'izolacji',
    if (a.rcd == Verdict.incomplete) 'czasu RCD',
  ];
}

/// Usterki wpisywane same do PDF.
List<String> faults(Protocol p) => [
  for (final (i, c) in p.ordered.indexed)
    if (explain(p, c) case final why when why.isNotEmpty)
      'Punkt ${i + 1} ${[c.name, placeName(c.floor, c.room)].where((s) => s.isNotEmpty).join(', ')}: ${why.join('; ')}',
];
