/// Jak wypełnić poszczególne kroki protokołu; kolejność jak w pasku kroków.
typedef HelpField = ({String name, String what});

const List<List<HelpField>> stepHelp = [
  [
    (
      name: 'Dane klienta',
      what: 'Pochodzą z kartoteki. Poprawki zostają w tym protokole, chyba że zapiszesz je w karcie klienta.',
    ),
    (
      name: 'Adres obiektu',
      what: 'Zostaw puste, gdy badany obiekt jest pod adresem klienta.',
    ),
    (
      name: 'Wykonawcy, przyrząd i normy',
      what: 'Stałe dane ustawiasz raz w „Danych do protokołów”.',
    ),
    (
      name: 'Poprawka 2/3',
      what: 'Surowsza ocena pętli zwarcia: przewody pod obciążeniem się nagrzewają.',
    ),
  ],
  [
    (
      name: 'Dodaj oględziny',
      what: 'Wybierz listy, które dotyczą tego obiektu.',
    ),
    (
      name: 'Ocena punktu',
      what:
          'Zgodne, niezgodne albo nie dotyczy. Na komputerze klawisze 1, 2, 3.',
    ),
    (
      name: 'Pozostałe: zgodne',
      what: 'Używaj dopiero po obejrzeniu wszystkiego, co zostało.',
    ),
    (name: 'Uwaga', what: 'Przy niezgodności napisz, co i gdzie jest nie tak.'),
  ],
  [
    (
      name: 'Zabezpieczenie',
      what: 'Aparat chroniący obwód, przepisany z obudowy, np. B16.',
    ),
    (
      name: 'Zs [Ω]',
      what: 'Odczyt pomiaru L-PE w punkcie. Ik i dopuszczalna wartość liczą się same.',
    ),
    (
      name: 'RCD',
      what: 'Czas zadziałania [ms] i prąd zadziałania [mA] z miernika.',
    ),
    (
      name: 'Izolacja [MΩ]',
      what: 'Raz na obwód. Wpisuj tak, jak pokazuje miernik, także „>999”.',
    ),
    (name: 'R PE [Ω]', what: 'Ciągłość przewodu ochronnego.'),
    (
      name: 'Puste pole',
      what: 'Znaczy „nie zmierzono”. Program niczego nie dopisuje sam.',
    ),
  ],
  [
    (
      name: 'Dodaj badanie',
      what: 'Uziomy, kable, silniki, zasilanie, metryka i inne.',
    ),
    (
      name: 'Uziom',
      what: 'Wpisz odczyt, stan gruntu i pogodę. Program policzy R = RE × Kp.',
    ),
    (name: 'Tabele', what: 'Jeden wiersz to jeden badany element.'),
  ],
  [
    (
      name: 'Zdjęcia i rysunki',
      what: 'Dodaj zdjęcie z pliku lub aparatu albo narysuj szkic.',
    ),
  ],
  [
    (
      name: 'Braki',
      what: 'Dotknij braku, żeby przejść do kroku, którego dotyczy.',
    ),
    (name: 'Orzeczenie i podpis', what: 'Uzupełnij przed utworzeniem PDF.'),
  ],
];

const List<(String, List<(String, String)>)> shortcutHelp = [
  (
    'Cały protokół',
    [
      ('Ctrl+1…6', 'krok 1–6'),
      ('F1', 'instrukcja pomiaru'),
      ('Ctrl+F', 'szukaj punktu'),
      ('Ctrl+Z', 'cofnij zmianę w punktach i oględzinach'),
      ('Ctrl+P', 'PDF'),
      ('?', 'ta lista'),
    ],
  ),
  (
    'Pomiary',
    [
      ('Enter, ↑, ↓', 'poruszanie po arkuszu'),
      ('Tab', 'komórka w prawo'),
      ('Ctrl+N', 'nowy punkt'),
      ('Ctrl+Shift+N', 'seria punktów'),
      ('Ctrl+D', 'powiel punkt bez odczytów'),
      ('Ctrl+Enter', 'szybkie wpisywanie: następny bez pomiaru'),
    ],
  ),
  (
    'Oględziny (w otwartej liście)',
    [('1, 2, 3', 'zgodne, niezgodne, nie dotyczy')],
  ),
];
