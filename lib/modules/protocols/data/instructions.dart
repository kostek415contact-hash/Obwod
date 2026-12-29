/// Krótkie instrukcje wykonania pomiarów. To ściąga do pracy w terenie: nie
/// zastępuje normy, instrukcji miernika ani przepisów BHP.
typedef Instruction = ({String id, String title, List<String> steps});

const List<Instruction> instructions = [
  (
    id: 'start',
    title: 'Kolejność i bezpieczeństwo',
    steps: [
      'Sprawdź ważność świadectwa wzorcowania miernika oraz stan przewodów i sond.',
      'Najpierw oględziny instalacji.',
      'Bez napięcia: ciągłość przewodów, potem rezystancja izolacji.',
      'Pod napięciem: samoczynne wyłączenie (pętla zwarcia), RCD, biegunowość, kolejność faz i próby działania.',
      'Przed pomiarem bez napięcia wyłącz, zabezpiecz przed załączeniem i sprawdź brak napięcia.',
      'Pracuj zgodnie z instrukcją bezpiecznej pracy, we dwie osoby tam, gdzie jest to wymagane.',
    ],
  ),
  (
    id: 'visual',
    title: 'Oględziny',
    steps: [
      'Rób je przed pomiarami, najlepiej przy wyłączonym zasilaniu.',
      'Ochrona podstawowa: izolacja, obudowy i osłony całe, brak dostępu do części czynnych.',
      'Przewody: przekrój, kolory, mocowanie, przejścia i zaciski bez śladów grzania.',
      'Zabezpieczenia i RCD: dobór, nastawy, selektywność oraz czytelne opisy obwodów.',
      'PE i połączenia wyrównawcze: ciągłe, przykręcone, bez łączników po drodze.',
      'Warunki otoczenia: stopień IP, strefy w łazience, dostęp do rozdzielnicy.',
      'Schematy, tabliczki i ostrzeżenia na miejscu; niezgodność opisz: co i gdzie.',
    ],
  ),
  (
    id: 'continuity',
    title: 'Ciągłość przewodów ochronnych',
    steps: [
      'Wyłącz zasilanie i sprawdź brak napięcia.',
      'Ustaw pomiar ciągłości prądem co najmniej 200 mA.',
      'Skompensuj rezystancję przewodów pomiarowych (zerowanie).',
      'Mierz między główną szyną uziemiającą (lub PE rozdzielnicy) a stykiem ochronnym każdego punktu i częściami dostępnymi.',
      'Sprawdź też połączenia wyrównawcze: wodę, gaz, ogrzewanie, konstrukcje metalowe.',
      'Wynik powinien odpowiadać długości i przekrojowi przewodu; skok wartości oznacza zły styk.',
    ],
  ),
  (
    id: 'earth',
    title: 'Uziemienia',
    steps: [
      'Odłącz uziom od instalacji (zacisk probierczy), gdy to możliwe i bezpieczne.',
      'Metoda 3-biegunowa: sondę prądową wbij daleko od uziomu, napięciową mniej więcej w 62% tej odległości, w linii.',
      'Przesuń sondę napięciową o kilka metrów w obie strony; wyniki powinny być zbliżone.',
      'Gdy uziomu nie można odłączyć, użyj cęgów, o ile układ uziomów tworzy zamkniętą pętlę prądu.',
      'Zapisz stan gruntu i pogodę; program policzy R = RE × Kp.',
    ],
  ),
  (
    id: 'cables',
    title: 'Izolacja kabli',
    steps: [
      'Wyłącz kabel spod napięcia, zabezpiecz przed załączeniem i sprawdź brak napięcia.',
      'Rozładuj kabel i odłącz odbiory oraz aparaty na obu końcach.',
      'Dobierz napięcie probiercze do kabla i mierz każdą parę żył.',
      'Poczekaj na ustalenie się wskazania, zwłaszcza przy długim kablu.',
      'Po każdym pomiarze rozładuj badane żyły.',
    ],
  ),
  (
    id: 'motors',
    title: 'Izolacja silników',
    steps: [
      'Wyłącz zasilanie, zabezpiecz przed załączeniem i sprawdź brak napięcia.',
      'Odłącz przewody zasilające i urządzenia pomocnicze.',
      'Rozładuj badane uzwojenie (uziemienie, dla silników do 1 kV około minuty).',
      'Mierz uzwojenia względem obudowy, a gdy są rozdzielone, także między sobą.',
      'Po pomiarze ponownie rozładuj uzwojenie.',
    ],
  ),
  (
    id: 'switches',
    title: 'Styczniki i wyłączniki',
    steps: [
      'Wyłącz zasilanie po obu stronach aparatu i sprawdź brak napięcia.',
      'Odłącz obwody elektroniczne, które napięcie próby mogłoby uszkodzić.',
      'Przy zamkniętych torach mierz między biegunami i względem obudowy.',
      'Przy otwartym aparacie mierz każdy tor (wejście–wyjście).',
      'Dla stycznika zmierz też cewkę względem obudowy (A1-PE).',
    ],
  ),
  (
    id: 'transformers',
    title: 'Transformatory',
    steps: [
      'Wyłącz i uziem obie strony, sprawdź brak napięcia i odłącz przewody.',
      'Oczyść i osusz izolatory.',
      'Mierz GN–DN, GN–obudowa i DN–obudowa; pozostałe uzwojenia uziem.',
      'Po każdym pomiarze rozładuj uzwojenie.',
    ],
  ),
  (
    id: 'insulation',
    title: 'Rezystancja izolacji',
    steps: [
      'Wyłącz zasilanie obwodu i sprawdź brak napięcia.',
      'Odłącz odbiorniki, zasilacze, ściemniacze i ograniczniki przepięć. Gdy się nie da, mierz 250 V; minimum nadal wynosi 1 MΩ.',
      'W układzie TN rozłącz N od PE na czas pomiaru, a po nim połącz z powrotem.',
      'Włącz łączniki, żeby zmierzyć także przewody za nimi.',
      'Mierz między żyłami czynnymi oraz między żyłami czynnymi a PE (PE połączony z ziemią).',
      'Napięcie próby: SELV i PELV 250 V (min. 0,5 MΩ), obwody do 500 V próba 500 V (min. 1 MΩ), powyżej 500 V próba 1000 V (min. 1 MΩ).',
      'Po pomiarze rozładuj obwód, przywróć połączenia i podłącz urządzenia.',
    ],
  ),
  (
    id: 'loop',
    title: 'Pętla zwarcia (samoczynne wyłączenie)',
    steps: [
      'Pomiar pod napięciem. Wcześniej potwierdź ciągłość PE.',
      'Sprawdź w mierniku napięcie i obecność przewodu ochronnego.',
      'Mierz L-PE w każdym punkcie: gnieździe i oprawie z częścią przewodzącą dostępną.',
      'W obwodzie za RCD użyj funkcji pomiaru bez wyzwalania wyłącznika.',
      'Warunek: Zs nie większe niż U0 / Ia, gdzie Ia to prąd powodujący wyłączenie w wymaganym czasie.',
      'W układzie TT z RCD sprawdza się RA × IΔn nie większe niż 50 V.',
    ],
  ),
  (
    id: 'rcd',
    title: 'Wyłączniki różnicowoprądowe',
    steps: [
      'Naciśnij przycisk TEST: wyłącznik musi zadziałać.',
      'Wybierz w mierniku typ (AC, A, B), IΔn oraz zwykły albo selektywny.',
      'Czas przy IΔn: zwykły najwyżej 300 ms, selektywny od 130 do 500 ms.',
      'Prąd zadziałania zmierz narastającym prądem sinusoidalnym: od 0,5 IΔn do IΔn.',
      'Sprawdź napięcie dotykowe: najwyżej 50 V.',
      'Jeden wyłącznik bada się raz; zmierz pętlę i ciągłość w punktach za nim.',
      'Po próbach załącz wyłącznik i sprawdź, czy obwody mają zasilanie.',
    ],
  ),
  (
    id: 'functional',
    title: 'Biegunowość, kolejność faz i próby działania',
    steps: [
      'Pomiary pod napięciem: tylko sprawnym przyrządem z osłoniętymi grotami.',
      'Sprawdź, czy łączniki jednobiegunowe przerywają przewód fazowy, a nie N.',
      'W gniazdach sprawdź położenie L, N i PE zgodnie z przyjętym układem.',
      'W obwodach trójfazowych sprawdź kolejność faz na rozdzielnicy i w gniazdach.',
      'Uruchom aparaty, napędy, blokady i wyłączniki awaryjne: działają jak powinny.',
    ],
  ),
  (
    id: 'lightning',
    title: 'Instalacja odgromowa',
    steps: [
      'Nie badaj w czasie burzy ani gdy burza się zbliża.',
      'Obejrzyj zwody, przewody odprowadzające, mocowania i ochronę przed korozją.',
      'Sprawdź ciągłość połączeń od zwodów do zacisków probierczych.',
      'Rozłącz zacisk probierczy i zmierz rezystancję każdego uziomu.',
      'Zapisz stan gruntu i pogodę, a po pomiarze skręć i zabezpiecz zaciski.',
    ],
  ),
];

/// Częste błędy, po identyfikatorze rozdziału.
const Map<String, List<String>> mistakes = {
  'visual': [
    'Ocena „zgodne” bez otwarcia rozdzielnicy.',
    'Niezgodność bez opisu, gdzie jest.',
  ],
  'functional': ['Sprawdzenie tylko jednego gniazda z kilku.'],
  'lightning': [
    'Pomiar uziomu bez rozłączenia zacisku probierczego.',
    'Zacisk niezłożony po pomiarze.',
  ],
  'cables': [
    'Kabel nierozładowany po pomiarze.',
    'Odczyt spisany, zanim wskazanie się ustaliło.',
  ],
  'motors': ['Nieodłączone urządzenia pomocnicze.'],
  'switches': ['Elektronika nieodłączona przed próbą.'],
  'transformers': ['Druga strona niezuziemiona podczas pomiaru.'],
  'continuity': [
    'Brak zerowania przewodów pomiarowych zawyża wynik.',
    'Pomiar przy załączonym zasilaniu.',
  ],
  'insulation': [
    'Nieodłączona elektronika: może się uszkodzić i zaniża wynik.',
    'N nadal połączony z PE.',
  ],
  'loop': ['Zły styk sond.', 'Pomiar przed sprawdzeniem ciągłości PE.'],
  'rcd': [
    'Zły typ lub IΔn ustawiony w mierniku.',
    'Niezałączony wyłącznik po próbach.',
  ],
  'earth': [
    'Sonda napięciowa zbyt blisko uziomu lub sondy prądowej.',
    'Brak zapisu o stanie gruntu i pogodzie.',
  ],
};

/// Czy przy danym badaniu instalacja ma być pod napięciem.
const Map<String, String> voltageState = {
  'visual': 'najlepiej bez napięcia',
  'continuity': 'bez napięcia',
  'insulation': 'bez napięcia',
  'loop': 'pod napięciem',
  'rcd': 'pod napięciem',
  'functional': 'pod napięciem',
  'earth': '3 sondy',
  'lightning': 'nie w czasie burzy',
  'cables': 'bez napięcia',
  'motors': 'bez napięcia',
  'switches': 'bez napięcia',
  'transformers': 'bez napięcia',
};
