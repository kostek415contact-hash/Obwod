import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/cables.dart';
import 'package:obwod/modules/protocols/data/earth.dart';
import 'package:obwod/modules/protocols/data/machines.dart';
import 'package:obwod/modules/protocols/data/other.dart';
import 'package:obwod/modules/protocols/data/rows.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Badania dokładane do protokołu obok pomiarów punktów. Treść trzyma płaska
/// mapa [Protocol.forms]: „visual” = dodane, „visual.ochrona” = ocena,
/// „visual.ochrona.n” = uwaga. Płaska mapa łączy się przy synchronizacji
/// pole po polu.
class Survey {
  const Survey(
    this.id,
    this.group,
    this.title, {
    this.items = const [],
    this.fields = const [],
    this.table = false,
  });
  final String id, group, title;

  /// Lista do oceny: (stały klucz, treść).
  final List<(String, String)> items;
  final List<SurveyField> fields;

  bool get isChecklist => items.isNotEmpty;

  /// Tabela pomiarów ([tableRows]); [fields] to opis pod nią.
  final bool table;
}

class SurveyField {
  const SurveyField(
    this.key,
    this.label, {
    this.picks = const [],
    this.head = '',
    this.lines = 1,
    this.help = '',
  });
  final String key, label;
  final List<String> picks;

  /// Nagłówek przed polem.
  final String head;
  final int lines;

  /// Co wpisać i skąd to wziąć; widać pod polem.
  final String help;
}

/// Oceny: zgodne, niezgodne, nie dotyczy.
const ratings = {'C': 'zgodne', 'NC': 'niezgodne', 'ND': 'nie dotyczy'};

const surveys = <Survey>[
  Survey(
    'visual',
    'Oględziny',
    'Oględziny instalacji (PN-HD 60364-6:2016-07)',
    items: [
      ('ochrona', 'Środki ochrony przed porażeniem prądem'),
      ('pozar', 'Przegrody ogniowe i ochrona przed skutkami cieplnymi'),
      ('przewody', 'Przekroje przewodów: obciążalność i spadek napięcia'),
      ('aparaty', 'Dobór i nastawy zabezpieczeń oraz sygnalizacji'),
      ('spd', 'Ochrona przeciwprzepięciowa'),
      (
        'odlaczanie',
        'Aparaty do odłączania i łączenia we właściwych miejscach',
      ),
      ('wplywy', 'Osprzęt odpowiedni do warunków otoczenia'),
      ('barwy', 'Oznaczenie przewodów neutralnych i ochronnych'),
      ('schematy', 'Schematy, tablice ostrzegawcze i informacje'),
      ('opisy', 'Opisy obwodów, zabezpieczeń, łączników i zacisków'),
      ('polaczenia', 'Połączenia i zakończenia przewodów'),
      ('pe', 'Przewody ochronne i połączenia wyrównawcze: obecność, ciągłość'),
      ('dostep', 'Dostęp do urządzeń przy obsłudze i konserwacji'),
      ('emc', 'Ochrona przed zakłóceniami elektromagnetycznymi'),
      ('uziemienie', 'Uziemienie części przewodzących dostępnych'),
      ('trasy', 'Dobór i montaż przewodów oraz tras kablowych'),
    ],
  ),
  Survey(
    'earth',
    'Pomiary',
    'Uziemienia (R = RE × Kp)',
    table: true,
    fields: [
      SurveyField(
        'grunt',
        'Pogoda w dniu pomiaru',
        picks: ['bez opadów', 'po opadach', 'mróz'],
      ),
      SurveyField('metoda', 'Metoda pomiaru', picks: ['3-biegunowa', 'cęgowa']),
      SurveyField('uwagi', 'Uwagi', lines: 4),
    ],
  ),
  Survey(
    'cables',
    'Pomiary',
    'Izolacja kabli',
    table: true,
    fields: [SurveyField('uwagi', 'Uwagi', lines: 4)],
  ),
  Survey(
    'motors',
    'Pomiary',
    'Izolacja silników',
    table: true,
    fields: [SurveyField('uwagi', 'Uwagi', lines: 4)],
  ),
  Survey(
    'switches',
    'Pomiary',
    'Styczniki i wyłączniki (izolacja)',
    table: true,
    fields: [SurveyField('uwagi', 'Uwagi', lines: 4)],
  ),
  Survey(
    'transformers',
    'Pomiary',
    'Transformatory (izolacja)',
    table: true,
    fields: [SurveyField('uwagi', 'Uwagi', lines: 4)],
  ),
  Survey('other', 'Pomiary', 'Pozostałe pomiary', table: true),
  Survey(
    'lightningVisual',
    'Oględziny',
    'Oględziny instalacji odgromowej i uziomów',
    items: [
      ('zwody', 'Zwody: kompletne, bez uszkodzeń i korozji'),
      ('odprowadzajace', 'Przewody odprowadzające: ciągłe i bez uszkodzeń'),
      ('mocowania', 'Mocowania i uchwyty w dobrym stanie'),
      ('zaciski', 'Zaciski probiercze dostępne i sprawne'),
      ('korozja', 'Połączenia zabezpieczone przed korozją'),
      ('strefa', 'Brak elementów dachu poza strefą ochronną'),
      ('odstepy', 'Zachowane odstępy izolacyjne'),
      ('uziomy', 'Przewody uziemiające i widoczne części uziomów'),
      ('przepiecia', 'Połączenia wyrównawcze i ograniczniki przepięć'),
    ],
  ),
  Survey(
    'condition',
    'Ocena stanu technicznego',
    'Ocena stanu technicznego instalacji po badaniach',
    items: [
      ('projekt', 'Instalacja zgodna z przeznaczeniem i projektem'),
      ('zlacze', 'Złącze dostępne dla obsługi i zabezpieczone przed obcymi'),
      ('pen', 'Osobne przewody N i PE w obwodach rozdzielczych i odbiorczych'),
      ('rcd', 'Wyłączniki różnicowoprądowe lub inna ochrona dodatkowa'),
      ('nadpradowe', 'Zabezpieczenia nadprądowe w obwodach odbiorczych'),
      ('selektywnosc', 'Selektywność zabezpieczeń'),
      ('wyrownawcze', 'Główne i miejscowe połączenia wyrównawcze'),
      ('spd', 'Ochrona przeciwprzepięciowa'),
      ('licznik', 'Licznik dostępny i zabezpieczony przed ingerencją'),
      ('obwody', 'Wydzielone obwody: oświetlenie, gniazda, łazienka, kuchnia'),
      ('trasy', 'Przewody prowadzone prosto, równolegle do ścian i stropów'),
      ('kolizje', 'Brak kolizji z innymi instalacjami'),
      ('pwp', 'Przeciwpożarowy wyłącznik prądu tam, gdzie jest wymagany'),
      ('pwpMiejsce', 'Wyłącznik ppoż. przy wejściu lub złączu i oznakowany'),
      ('pv', 'Wyłącznik awaryjny fotowoltaiki lub magazynu energii'),
      ('awaryjne', 'Oświetlenie awaryjne i ewakuacyjne tam, gdzie wymagane'),
      ('odgromowa', 'Ochrona odgromowa obiektu'),
    ],
  ),
  Survey(
    'supply',
    'Informacje',
    'Charakterystyka zasilania i układ uziemienia',
    fields: [
      SurveyField(
        'uziom',
        'Uziemienie',
        help: 'Skąd instalacja ma uziemienie. Dostawca energii: przewód PEN lub PE przychodzi z sieci (układy TN). Uziom odbiorcy: własny uziom obiektu (TT, IT). Dostawca i odbiorca: z sieci, a do tego własny uziom połączony z szyną PE.',
        picks: ['dostawca energii', 'uziom odbiorcy', 'dostawca i odbiorca'],
      ),
      SurveyField(
        'zyly',
        'Przewody czynne',
        help: 'Jakie przewody zasilają obiekt, bez PE. 1-faz.: L i N. 3-faz. 4-przew.: L1, L2, L3 i N. 3-przew.: same fazy, bez N. DC: prąd stały.',
        picks: [
          'AC 1-faz. 2-przew. (LN)',
          'AC 3-faz. 4-przew. (LLLN)',
          'AC 3-faz. 3-przew. (LLL)',
          'DC',
        ],
      ),
      SurveyField(
        'u',
        'Napięcie U/U0 [V]',
        help: 'Napięcie znamionowe sieci, nie odczyt z miernika. 230 V przy jednej fazie, 400/230 V przy trzech (między fazami / faza do N).',
        picks: ['230', '400/230'],
      ),
      SurveyField(
        'f',
        'Częstotliwość [Hz]',
        help: 'Częstotliwość sieci. W Polsce 50 Hz.',
        picks: ['50'],
      ),
      SurveyField(
        'icc',
        'Największy spodziewany prąd zwarciowy Icc [kA]',
        help: 'Największy prąd zwarciowy na początku instalacji: Ik z miernika przy pomiarze pętli w rozdzielnicy głównej. Porównuje się go ze zdolnością zwarciową aparatów, np. 6 kA. Przy 3 fazach sprawdź też pętlę między fazami.',
      ),
      SurveyField(
        'ze',
        'Impedancja pętli przed instalacją Ze [Ω]',
        help: 'Impedancja pętli L–PE na samym początku instalacji, na zasilaniu rozdzielnicy głównej. Pokazuje, ile wnosi sama sieć. Wpisz tylko zmierzoną.',
      ),
      SurveyField(
        'typ',
        'Zabezpieczenie przedlicznikowe: typ',
        help: 'Zabezpieczenie przy liczniku, przed instalacją: wkładka topikowa (gG) albo wyłącznik nadprądowy (B lub C). Odczytaj z aparatu; gdy jest zaplombowany i nie widać, sprawdź umowę lub warunki przyłączenia.',
        head: 'Zasilanie przychodzące',
        picks: ['wkładka gG', 'wyłącznik B', 'wyłącznik C'],
      ),
      SurveyField(
        'in',
        'Prąd znamionowy [A]',
        help: 'Liczba z tego zabezpieczenia, np. C25 to 25 A.',
        picks: ['16', '20', '25', '32'],
      ),
      SurveyField(
        'rcd',
        'Czułość RCD [mA]',
        help: 'Wyłącznik różnicowoprądowy na wejściu całej instalacji, jeśli jest: jego prąd IΔn, np. 300 mA. „brak”, gdy RCD są tylko na obwodach.',
        picks: ['brak', '30', '300'],
      ),
      SurveyField(
        'drugie',
        'Alternatywne źródło zasilania',
        help: 'Inne źródło, które może zasilać instalację. „brak”, gdy nie ma żadnego.',
        picks: ['brak', 'fotowoltaika', 'agregat', 'magazyn energii'],
      ),
    ],
  ),
  Survey(
    'card',
    'Informacje',
    'Metryka urządzenia piorunochronnego',
    fields: [
      SurveyField('obiekt', 'Obiekt budowlany (adres, nazwa)', lines: 3),
      SurveyField('dnia', 'Wykonany dnia'),
      SurveyField('wykonawca', 'Nazwa i adres wykonawcy', lines: 3),
      SurveyField('projektant', 'Jednostka projektowa', lines: 3),
      SurveyField(
        'rodzaj',
        'Rodzaj obiektu',
        head: '1. Opis obiektu budowlanego',
        picks: [
          'mieszkalny',
          'gospodarczy',
          'przemysłowy',
          'użyteczności publ.',
        ],
      ),
      SurveyField(
        'pokrycie',
        'Pokrycie dachu',
        picks: ['blacha', 'blachodachówka', 'dachówka', 'papa', 'eternit'],
      ),
      SurveyField(
        'konstrukcja',
        'Konstrukcja dachu',
        picks: ['drewniana', 'stalowa', 'żelbetowa'],
      ),
      SurveyField(
        'sciany',
        'Ściany',
        picks: ['murowane', 'żelbetowe', 'drewniane', 'płyta warstwowa'],
      ),
      SurveyField(
        'zwody',
        'Zwody',
        head: '2. Opis urządzenia piorunochronnego',
        picks: ['poziome, drut FeZn 8 mm', 'pionowe (maszty)', 'naturalne'],
        lines: 3,
      ),
      SurveyField(
        'odprowadzajace',
        'Przewody odprowadzające',
        picks: ['drut FeZn 8 mm', 'naturalne (konstrukcja)'],
        lines: 3,
      ),
      SurveyField(
        'zaciski',
        'Zaciski zbiorcze (probiercze)',
        picks: ['w skrzynkach w gruncie', 'na elewacji'],
        lines: 3,
      ),
      SurveyField(
        'uziemiajace',
        'Przewody uziemiające',
        picks: ['bednarka FeZn 25×4 mm', 'bednarka FeZn 30×4 mm'],
        lines: 3,
      ),
      SurveyField(
        'uziomy',
        'Uziomy',
        picks: ['otokowy', 'fundamentowy', 'pionowe (szpilki)', 'poziomy'],
        lines: 3,
      ),
      SurveyField(
        'autor',
        'Opis i schemat wykonał (imię, nazwisko, adres)',
        head: '3. Schemat (narysuj w zakładce Zdjęcia)',
        lines: 2,
      ),
    ],
  ),
];

/// Badania dodane do protokołu, w stałej kolejności.
List<Survey> surveysOf(Protocol p) => [
  for (final s in surveys)
    if (p.forms[s.id] != null) s,
];

/// Punkty listy razem z dopisanymi przez użytkownika („condition.own.<id>”).
List<(String, String)> surveyItems(Protocol p, Survey s) {
  final prefix = '${s.id}.own.';
  final own = [
    for (final e in p.forms.entries)
      if (e.key.startsWith(prefix) &&
          !e.key.substring(prefix.length).contains('.'))
        ('own.${e.key.substring(prefix.length)}', e.value),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [...s.items, ...own];
}

List<MeasureRow> tableRows(Protocol p, String survey) => switch (survey) {
  'cables' => cableRows(p),
  'earth' => earthRows(p),
  'other' => otherRows(p),
  _ => machineRows(p, survey),
};

/// Nazwa pojedynczego wiersza w opisach i usterkach.
const rowNames = {
  'cables': 'Kabel',
  'motors': 'Silnik',
  'switches': 'Aparat',
  'transformers': 'Transformator',
};

int unrated(Protocol p, Survey s) {
  if (s.table) {
    final rows = tableRows(p, s.id);
    // sama tabela bez wierszy to też brak
    return rows.isEmpty
        ? 1
        : rows.where((r) => r.verdict == Verdict.incomplete).length;
  }
  return surveyItems(
    p,
    s,
  ).where((i) => !ratings.containsKey(p.forms['${s.id}.${i.$1}'])).length;
}

/// Ocena listy; pola opisowe nie mają oceny.
Verdict? surveyVerdict(Protocol p, Survey s) {
  if (s.table) {
    final rows = [for (final r in tableRows(p, s.id)) r.verdict];
    if (rows.contains(Verdict.fail)) return Verdict.fail;
    return unrated(p, s) > 0 ? Verdict.incomplete : Verdict.ok;
  }
  if (!s.isChecklist) return null;
  final values = [
    for (final i in surveyItems(p, s)) p.forms['${s.id}.${i.$1}'],
  ];
  if (values.contains('NC')) return Verdict.fail;
  return unrated(p, s) > 0 ? Verdict.incomplete : Verdict.ok;
}

/// Niezgodności z list, do usterek w PDF.
List<String> surveyFaults(Protocol p) => [
  for (final MapEntry(key: survey, value: what) in rowNames.entries)
    if (p.forms[survey] != null)
      for (final (i, r) in tableRows(p, survey).cast<InsulationRow>().indexed)
        if (r.verdict == Verdict.fail)
          '$what ${i + 1}${r.name.isEmpty ? '' : ' ${r.name}'}: izolacja '
              '${r.weakest} MΩ, wymagane ${r.required} MΩ',
  if (p.forms['earth'] != null)
    for (final (i, r) in earthRows(p).indexed)
      if (r.verdict == Verdict.fail)
        'Uziom ${i + 1}${r.name.isEmpty ? '' : ' ${r.name}'}: rezystancja '
            '${formatNumber(r.corrected)} Ω przekracza ${r.get('ra')} Ω',
  if (p.forms['other'] != null)
    for (final r in otherRows(p))
      if (r.verdict == Verdict.fail)
        '${r.get('rodzaj')} ${r.name}: ocena negatywna'.trim(),
  for (final s in surveysOf(p))
    for (final (key, text) in surveyItems(p, s))
      if (p.forms['${s.id}.$key'] == 'NC')
        '${s.group == 'Oględziny' ? 'Oględziny' : 'Ocena stanu'}: $text'
            '${p.forms['${s.id}.$key.n'] == null ? '' : ' (${p.forms['${s.id}.$key.n']})'}',
];
