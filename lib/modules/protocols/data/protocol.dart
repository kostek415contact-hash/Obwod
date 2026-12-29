import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/modules/protocols/data/forms.dart';
import 'package:obwod/modules/protocols/data/signature.dart';
import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/tree.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/data/assessment.dart';

const testKinds = ['okresowe', 'odbiorcze', 'po remoncie'];

const installations = ['nowa', 'rozbudowa', 'modyfikacja', 'istniejąca'];

/// Domyślny wykaz; w protokole można go zmienić.
const defaultNorms =
    'Ustawa z dnia 7 lipca 1994 r. Prawo budowlane\n'
    'Ustawa z dnia 10 kwietnia 1997 r. Prawo energetyczne\n'
    'Rozporządzenie MFiG z dnia 20 listopada 2026 r. w sprawie warunków technicznych budynków (Dz.U. 2026 poz. 1579)\n'
    'Rozporządzenie Ministra Energii z dnia 28 sierpnia 2019 r. w sprawie bezpieczeństwa i higieny pracy przy urządzeniach energetycznych\n'
    'Rozporządzenie Ministra Klimatu i Środowiska z dnia 1 lipca 2022 r. w sprawie stwierdzania posiadania kwalifikacji\n'
    'PN-HD 60364-6:2016-07 (ze zm. A11:2017-10, A12:2017-11) Instalacje elektryczne niskiego napięcia. Sprawdzanie\n'
    'PN-HD 60364-4-41:2017-09 (ze zm. A11:2017-11, A12:2020-01) Ochrona przed porażeniem elektrycznym\n'
    'PN-HD 60364-5-54:2011 (ze zm. A11:2017-11, A1:2023-04) Układy uziemiające i przewody ochronne\n'
    'PN-EN IEC 61557-1:2022-06 i pozostałe części PN-EN 61557 Przyrządy do sprawdzania środków ochrony\n'
    'PN-EN 60898-1:2019-02 (ze zm. A1:2024-09, A11:2025-03) Wyłączniki nadprądowe\n'
    'PN-EN 61008-1:2013-05, PN-EN 61009-1:2013-06 (ze zm.) Wyłączniki różnicowoprądowe';

/// Poprzedni wykaz domyślny (do 0.43), bez zmian do norm. Kto go nie zmieniał,
/// dostaje w nowych protokołach aktualny.
const olderDefaultNorms =
    'Ustawa z dnia 7 lipca 1994 r. Prawo budowlane\n'
    'Ustawa z dnia 10 kwietnia 1997 r. Prawo energetyczne\n'
    'Rozporządzenie MFiG z dnia 20 listopada 2026 r. w sprawie warunków technicznych budynków (Dz.U. 2026 poz. 1579)\n'
    'Rozporządzenie Ministra Energii z dnia 28 sierpnia 2019 r. w sprawie bezpieczeństwa i higieny pracy przy urządzeniach energetycznych\n'
    'Rozporządzenie Ministra Klimatu i Środowiska z dnia 1 lipca 2022 r. w sprawie stwierdzania posiadania kwalifikacji\n'
    'PN-HD 60364-6:2016-07 Instalacje elektryczne niskiego napięcia. Sprawdzanie\n'
    'PN-HD 60364-4-41:2017-09 Ochrona przed porażeniem elektrycznym\n'
    'PN-HD 60364-5-54 Układy uziemiające i przewody ochronne\n'
    'PN-EN 61557 Przyrządy do sprawdzania środków ochrony\n'
    'PN-EN 60898-1 Wyłączniki nadprądowe\n'
    'PN-EN 61008-1, PN-EN 61009-1 Wyłączniki różnicowoprądowe';

/// Wykaz domyślny z wersji 0.6; nie przenosimy go do nowych protokołów.
const previousDefaultNorms =
    'PN-HD 60364-6:2016-07 Instalacje elektryczne niskiego napięcia. Sprawdzanie\n'
    'PN-HD 60364-4-41:2017-09 Ochrona przed porażeniem elektrycznym\n'
    'PN-HD 60364-5-54 Układy uziemiające i przewody ochronne\n'
    'PN-EN 61557 Przyrządy do sprawdzania środków ochrony\n'
    'PN-EN 60898-1 Wyłączniki nadprądowe\n'
    'PN-EN 61008-1, PN-EN 61009-1 Wyłączniki różnicowoprądowe';

/// Pola tekstowe protokołu trzymane pod własnymi nazwami.
const protocolTexts = [
  'inspectorCert',
  'supervisorCert',
  'meterSerial',
  'works',
  'limitations',
  'deviations',
  'verdictNote',
  'meterCalibration',
  'inspectorValid',
  'supervisorValid',
  // zatwierdzanie: '' roboczy, 'submitted' oddany, 'approved' zatwierdzony
  'protocolState',
  'stateBy',
  'stateAt',
  'stateNote',
];

class Protocol {
  Protocol({
    String? id,
    this.clientId,
    this.title = '',
    int? createdAt,
    this.number = '',
    this.testKind = 'okresowe',
    this.nextDate = '',
    this.conditions = '',
    this.place = '',
    this.network = 'TN-C-S',
    this.u0 = 230,
    this.strict = false,
    this.inspector = '',
    this.supervisor = '',
    this.meter = '',
    this.norms = defaultNorms,
    this.notes = '',
    this.installation = 'istniejąca',
    this.signature = '',
    Map<String, String>? extra,
    Map<String, String>? forms,
    List<Circuit>? circuits,
    List<String>? pictures,
    List<String>? attachments,
  }) : id = id ?? newId(),
       pictures = pictures ?? [],
       attachments = attachments ?? [],
       extra = extra ?? {},
       forms = forms ?? {},
       createdAt = createdAt ?? now(),
       circuits = circuits ?? [];

  final String id;
  String? clientId;
  String title, place, network, inspector, supervisor, meter, notes, norms;
  String number, testKind, nextDate, conditions, installation;

  /// Zakodowany podpis klienta, pusty gdy nie ma.
  String signature;

  /// Odcisk tego, co klient podpisuje.
  String get fingerprint => Signature.fingerprint({
    'client': clientId,
    'title': title,
    'number': number,
    'place': place,
    'testKind': testKind,
    'network': network,
    'u0': u0,
    'strict': strict,
    'notes': notes,
    'nextDate': nextDate,
    'circuits': [for (final c in circuits) c.toJson()],
    // tylko gdy są: starsze podpisy zostają ważne
    if (pictures.isNotEmpty) 'pictures': pictures,
    if (attachments.isNotEmpty) 'attachments': attachments,
    if (forms.isNotEmpty) 'forms': forms,
    if (text('verdictNote').isNotEmpty) 'verdictNote': text('verdictNote'),
  });

  /// Podpis, o ile protokół nie zmienił się od jego złożenia.
  Signature? get signed {
    final s = Signature.decode(signature);
    return s?.print == fingerprint ? s : null;
  }

  /// Wartości pól z [protocolTexts].
  final Map<String, String> extra;
  String text(String key) => extra[key] ?? '';

  bool get submitted => text('protocolState') == 'submitted';
  bool get approved => text('protocolState') == 'approved';

  /// Krótki stan do list; pusty dla roboczego.
  String get stateLabel => approved
      ? 'zatwierdzony'
      : submitted
      ? 'do sprawdzenia'
      : text('stateNote').isNotEmpty
      ? 'do poprawy'
      : '';

  /// Linijka na wydruk; pusta, dopóki nikt nie zatwierdził.
  String get approvalLine {
    final at = int.tryParse(text('stateAt'));
    return !approved
        ? ''
        : [
            'Zatwierdził: ${text('stateBy')}'.trim(),
            if (at != null) formatDay(at),
          ].join(', ');
  }

  void mark(String state, String by, {String note = ''}) {
    extra['protocolState'] = state;
    extra['stateBy'] = by;
    extra['stateAt'] = '${now()}';
    extra['stateNote'] = note;
  }

  /// Dodatkowe badania, patrz [Survey].
  final Map<String, String> forms;
  int createdAt;
  double u0;
  bool strict;
  final List<Circuit> circuits;

  /// Zdjęcia i rysunki: identyfikatory z galerii zdjęć, gdzie jest też opis.
  final List<String> pictures;

  /// Całe strony tylko do tego protokołu (schemat, rzut); też z galerii.
  final List<String> attachments;

  /// Punkty w kolejności drzewa: tak są numerowane na ekranie i w PDF.
  List<Circuit> get ordered => [
    for (final g in groupCircuits(circuits)) ...g.circuits,
  ];

  String networkOf(Circuit c) => c.network.isEmpty ? network : c.network;

  /// Układy występujące w punktach, w stałej kolejności.
  List<String> get usedNetworks {
    final used = {for (final c in circuits) networkOf(c)};
    return used.isEmpty
        ? [network]
        : [
            for (final n in networks)
              if (used.contains(n)) n,
            ...used.difference(networks.toSet()),
          ];
  }

  Assessment assessCircuit(Circuit c) =>
      assess(c, network: networkOf(c), u0: u0, strict: strict, peMax: peMax);

  /// Przyjęta przez wykonującego największa rezystancja przewodu ochronnego;
  /// norma nie podaje jednej liczby, więc bez wpisu nie ma oceny.
  double? get peMax => parseNumber(forms['limit.pe'] ?? '');

  Verdict get verdict {
    final result = combine([
      ...circuits.map((c) => assessCircuit(c).verdict),
      for (final s in surveysOf(this)) ?surveyVerdict(this, s),
      if (missingShared(circuits).isNotEmpty) Verdict.incomplete,
    ]);
    // same oględziny bez pomiarów nie dają orzeczenia
    return result == Verdict.ok &&
            circuits.isEmpty &&
            !surveysOf(this).any((s) => s.table)
        ? Verdict.incomplete
        : result;
  }
}
