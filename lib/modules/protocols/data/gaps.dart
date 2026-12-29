import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';

/// Brak w protokole: opis i punkt, którego dotyczy (null: dane protokołu).
typedef Gap = ({String text, Circuit? circuit});

/// Co warto uzupełnić przed wydrukiem.
/// Znacznik w `forms`: punkty z USB czekają na porównanie z miernikiem.
const usbCheckKey = 'usb.check';

List<Gap> gaps(Protocol p) {
  Gap data(String text) => (text: text, circuit: null);
  return [
    if (p.forms.containsKey(usbCheckKey))
      data('Porównaj z miernikiem punkty odczytane przez USB'),
    if (p.clientId == null && p.place.isEmpty) data('Brak klienta i adresu'),
    if (p.inspector.isEmpty) data('Brak osoby wykonującej pomiary'),
    if (p.text('meterSerial').isEmpty) data('Brak numeru seryjnego przyrządu'),
    if (p.nextDate.isEmpty) data('Brak daty następnego badania'),
    if (p.circuits.isEmpty && surveysOf(p).isEmpty)
      data('Brak punktów pomiarowych'),
    if (expired(p, 'meterCalibration'))
      data('Termin wzorcowania przyrządu minął przed pomiarami'),
    if (expired(p, 'inspectorValid'))
      data('Uprawnienia wykonującego wygasły przed pomiarami'),
    if (p.supervisor.isNotEmpty && expired(p, 'supervisorValid'))
      data('Uprawnienia sprawdzającego wygasły przed pomiarami'),
    for (final s in surveysOf(p))
      if ((s.isChecklist || s.table) && unrated(p, s) > 0)
        data(
          s.table
              ? '${s.title}: brakuje pomiarów (${unrated(p, s)})'
              : '${s.title}: nieocenione punkty (${unrated(p, s)})',
        ),
    for (final m in missingShared(p.circuits)) data(m),
    for (final (i, c) in p.ordered.indexed)
      if (missingReadings(p, c) case final missing when missing.isNotEmpty)
        (
          text: 'Punkt ${i + 1} ${c.name}: brak ${missing.join(', ')}',
          circuit: c,
        ),
  ];
}

/// Czy termin z pola [key] minął przed dniem pomiarów.
bool expired(Protocol p, String key) {
  final until = parseDay(p.text(key));
  final d = DateTime.fromMillisecondsSinceEpoch(p.createdAt);
  return until != null && until.isBefore(DateTime(d.year, d.month, d.day));
}

List<String> missingReadings(Protocol p, Circuit c) {
  final a = p.assessCircuit(c);
  return [
    if (a.loop == Verdict.incomplete) c.zs == null ? 'Zs' : 'In zabezpieczenia',
    if (a.insulation == Verdict.incomplete) 'izolacji',
    if (a.rcd == Verdict.incomplete) 'czasu RCD',
  ];
}

/// Usterki wpisywane same do PDF.
List<String> faults(Protocol p) => [
  for (final (i, c) in p.ordered.indexed)
    if (explain(p, c) case final why when why.isNotEmpty)
      'Punkt ${i + 1} ${[c.name, placeName(c.level, c.room)].where((s) => s.isNotEmpty).join(', ')}: ${why.join('; ')}',
  ...surveyFaults(p),
];
