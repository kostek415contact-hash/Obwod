# Testy Obwodu 1.0.1

Rób po kolei: kolejne testy korzystają z danych z poprzednich. Każdy test ma
numer, czynność, **oczekiwany wynik** i powód, po co to sprawdzamy. Przy błędzie
zapisz numer, urządzenie (telefon, Linux, Windows) i zrób zrzut ekranu.

Gotowe: **OK** / **błąd** / **pominięty** (np. brak sprzętu).

## A. Przygotowanie (zanim cokolwiek zmienisz)

**1. Kopia z obecnej wersji.** Ustawienia → Kopia zapasowa → zrób kopię, na
telefonie wyślij ją poza telefon.
*Wynik:* plik kopii leży poza programem.
*Po co:* jedyny powrót, gdyby aktualizacja coś zepsuła.

**2. Zapisz stan.** Policz klientów, wyceny, protokoły i pozycje cennika.
Otwórz jeden protokół i zapamiętaj kilka wyników.
*Po co:* po aktualizacji porównasz, czy nic nie zginęło.

**3. Klucz podpisu.** Skopiuj `~/obwod-klucz` i hasło poza komputer.
*Po co:* bez nich nie wydasz kolejnej aktualizacji na Androida.

## B. Wydanie i aktualizacja

**4. Budowanie na GitHubie.** Po wypchnięciu otwórz zakładkę **Actions**.
*Wynik:* wszystkie zadania zielone (Android, Linux, Windows, testy serwera).
*Po co:* testów serwera i budowania Windows nie da się zrobić poza CI.

**5. Releases.** *Wynik:* wydanie 1.0.1 z plikiem `.apk` (bez `TESTOWY`),
`.tar.gz`, `.exe` i `SHA256SUMS`.

**6. Aktualizacja na telefonie** ze starej wersji (nie instaluj od nowa).
*Wynik:* program sam proponuje 1.0.1, instaluje się na starym, dane z testu 2 są.
*Po co:* to droga, którą dostaniesz każdą następną poprawkę.

**7. Aktualizacja na Linuksie** przyciskiem w Ustawieniach.
*Wynik:* jak w teście 6, po restarcie w Ustawieniach widać 1.0.1.

**8. Windows** (jeśli masz): instalacja i start. *Wynik:* program się otwiera.

**9. Serwer.** W kontenerze `obwod-update teraz`, potem `obwod-kopia stan`.
*Wynik:* bez błędów, widać datę ostatniej kopii.

## C. Baza testowa

Testy od D do K rób na **bazie testowej**, żeby nie śmiecić w prawdziwych
danych. Instrukcja: [SERWER.md](SERWER.md), „Dane testowe”.

**10. Włącz bazę testową** (Konto → Zarządzaj bazami), adres z portem 8091.
*Wynik:* na górze pasek „Pracujesz na bazie testowej”.
*Po co:* masz zawsze widzieć, że to nie prawdziwe dane.

## D. Firma, wygląd, cennik

**11. Dane firmy.** Ustawienia → Firma: nazwa, NIP (spróbuj wpisać litery).
*Wynik:* liter nie da się wpisać, dane się zapisują.

**12. Logo i uprawnienia.** Protokoły → Dane do protokołów: logo, pomiarowiec,
sprawdzający, miernik z datą wzorcowania.
*Po co:* to trafia na każdy PDF.

**13. Motywy.** Ustawienia → Wygląd: jasny, ciemny, większy tekst.
*Wynik:* wszystko czytelne, nic się nie ucina.

**14. Licencje.** Ustawienia → Program → Licencje. *Wynik:* lista bibliotek
i czcionka DejaVu.

**15. Nowa pozycja** w cenniku: usługa i materiał, przycisk „Zapisz i dodaj
następną”. *Wynik:* obie na liście, w oddzielnych grupach.

**16. Wklej z arkusza:** `Punkt testowy;szt.;100,00`.
*Wynik:* pozycja z ceną 100,00 zł.

**17. Zmień ceny o %** (np. 10). *Wynik:* 100,00 staje się 110,00.

**18. Usuń pozycję** w jej oknie. *Wynik:* pyta o potwierdzenie, znika.
*Po co:* to poprawka z 0.79.0.

## E. Klienci, wyceny, pieniądze

**19. Nowy klient** z telefonem, e-mailem i adresem. Spróbuj błędnego telefonu.
*Wynik:* klawiatura pasuje do pola, błędny numer jest zgłaszany.

**20. Karta klienta.** Zadzwoń i otwórz nawigację przyciskami.
Na telefonie przełącz Historia / Instalacja / Materiały.

**21. Wycena:** 2 usługi i 2 materiały, rabat 10%, VAT 23%.
*Wynik:* rabat zmniejsza **tylko robociznę**; policz na kalkulatorze.
*Po co:* błąd w kwotach jest najdroższy.

**22. Dodaj koszt** z rabatem i bez rabatu.
*Wynik:* osobna pozycja, suma zgadza się z kalkulatorem.

**23. PDF i podpis klienta.** *Wynik:* polskie znaki, logo, kwoty jak na ekranie.
Po podpisie zmień cenę: ma się pokazać
„Wycena zmieniła się po podpisie, podpisz ponownie.”

**24. Zmień cenę w cenniku**, otwórz zapisaną wycenę.
*Wynik:* wycena ma starą cenę.

**25. Zaliczka i płatność.** *Wynik:* „Do zapłaty” maleje o wpłatę.

**26. Dane do faktury** i pro forma (PDF). „Kopiuj wszystko”, wklej w notatniku.
*Wynik:* dane nabywcy i kwoty kompletne.

## F. Zlecenia i zdjęcia

**27. Nowe zlecenie** z godziną `15:18`. *Wynik:* widać w kalendarzu i na Dziś.

**28. Zdjęcia i opis** w zleceniu i u klienta (aparat i galeria).
*Wynik:* zdjęcia w karcie klienta, z pomieszczeniem.

## G. Zakupy, magazyn, paragony

**29. Zakupy:** dodaj ręcznie i z cennika, usuń jedną pozycję i „Cofnij”.
*Wynik:* pozycja wraca.

**30. Magazyn:** przyjmij, wydaj, zarezerwuj, cofnij rezerwację.
*Wynik:* stan i ilość zarezerwowana zgadzają się po każdym kroku.

**31. Minimum.** Ustaw minimum wyższe niż stan.
*Wynik:* materiał w „Do kupienia”.

**32. Kod kreskowy:** przypisz do materiału, zeskanuj. Dodaj `kod*100`.
*Wynik:* rozpoznaje materiał, karton liczy jako 100.

**33. Paragon:** skan na żywo i ze zdjęcia. Popraw źle odczytane nazwy.
*Wynik:* po „Przyjmij na magazyn” stan rośnie. Odczyt bywa niedokładny,
ważne, czy da się go wygodnie poprawić.

**34. Ten sam paragon drugi raz.** *Wynik:* ostrzeżenie, nic się nie dubluje.

## H. Rozdzielnice

**35. Nowa rozdzielnica:** rząd, RCD i kilka wyłączników, „Zapisz i następny”.

**36. Skanuj aparaty kamerą.** *Wynik:* podpowiedzi z napisów; typ RCD
wybierasz sam. Zapisz, ile aparatów odczytał dobrze.

**37. Naklejka na drzwiczki.** Wydrukuj albo otwórz PDF, zeskanuj kod telefonem.
*Wynik:* czytelny opis obwodów.

**38. Nowy protokół z tymi obwodami.** *Wynik:* punkty jak w rozdzielnicy.

## I. Protokół pomiarów

**39. Nowy protokół**, kroki: Dane, Oględziny, Pomiary, Inne pomiary, Zdjęcia,
Podsumowanie. *Wynik:* da się przejść w obie strony bez utraty wpisów.

**40. Seria** 4 punktów i 2 RCD. *Wynik:* dokładnie tyle punktów, ile wybrałeś.

**41. Szybkie wpisywanie:** pętla, RCD, izolacja.
*Wynik:* po „Dalej” od razu można pisać następny wynik.

**42. Ocena.** Wpisz wynik dobry, zły i nietypowy. Dla B16 (Ia = 80 A, 230 V)
granica Zs to **2,875 Ω**, a z poprawką 2/3 około **1,917 Ω**.
*Wynik:* ocena zgodna z granicą, przy nietypowym ostrzeżenie „Popraw / Zostaw”.
*Po co:* to najważniejsze miejsce. Sprawdź też kilka innych zabezpieczeń,
które znasz na pamięć.

**43. Uziom** ze współczynnikiem Kp (stan gruntu, rodzaj uziomu).
*Wynik:* wynik po korekcie zgadza się z Twoim obliczeniem.

**44. Z opisu / Z poprzedniego protokołu.** *Wynik:* punkty bez starych odczytów.

**45. Szkic i struktura** (komputer): zdjęcie w tle, punkty na rysunku.

**46. Podpis i zatwierdzenie:** „Oddaj do sprawdzenia” → „Zatwierdź”.
*Wynik:* zatwierdzonego nie da się edytować; „Zatwierdził” jest na PDF.

**47. PDF pełny i skrócony.** Przeczytaj cały: normy, dane, każdy wynik.
*Po co:* to dokument, pod którym się podpisujesz.

**48. Załącznik** (JPG lub PDF). *Wynik:* na końcu protokołu.

**49. Kod QR.** Pokaż kod na komputerze, w Protokołach na telefonie zeskanuj go
(pole szukania). *Wynik:* otwiera się ten protokół (po synchronizacji).

**50. Import `.pe6` i `.val6`.** *Wynik:* punkty, oględziny i inne pomiary jak
w pliku; porównaj z wydrukiem z Sonela. Danych klientów z tych plików nie
wrzucaj do repozytorium.

**51. MPI-520 przez USB** (jeśli masz miernik pod ręką).
*Wynik:* okno „SPRAWDŹ WYNIKI”; porównaj **każdy** wynik z ekranem miernika.
*Uwaga:* odczyt RCD i banków nie został sprawdzony na urządzeniu.

## J. Synchronizacja (telefon i komputer na tej samej bazie)

**52. Parowanie:** kod QR z komputera na telefonie. *Wynik:* po haśle te same dane.

**53. Zmiana na żywo.** Zmień klienta na komputerze.
*Wynik:* w kilka sekund widać na telefonie.

**54. Bez sieci.** Wyłącz Wi-Fi, dodaj wycenę, włącz.
*Wynik:* pasek pokazuje pracę na lokalnej kopii, potem wycena dochodzi.

**55. To samo pole na dwóch urządzeniach** bez sieci (dwa różne numery
telefonu), potem włącz sieć.
*Wynik:* na ekranie synchronizacji „Sprawdź” z obiema wartościami.

**56. Różne pola tego samego klienta** na dwóch urządzeniach bez sieci.
*Wynik:* obie zmiany zostają.

**57. Zdjęcie** dodane na telefonie pojawia się na komputerze.

**58. Masowe usunięcie:** bez sieci usuń 10 testowych pozycji cennika,
potem włącz sieć.
*Wynik:* przed usunięciem tylu rekordów program prosi o potwierdzenie.

**59. Płynność.** Po kilku dniach pracy: czy coś przycina przy zapisie?
*Po co:* 0.80.0 zmieniło sposób zbierania zmian.

## K. Pracownicy, zabezpieczenia, kopie

**60. Grupa i pracownik** (Więcej → Pracownicy), hasło od 8 znaków.
*Wynik:* krótsze jest odrzucane.

**61. Zaloguj się jako pracownik** na drugim urządzeniu.
*Wynik:* widzi tylko dozwolone działy; „tylko moi klienci” działa.

**62. PIN:** Ustawienia → Zabezpieczenia. Zostaw program w tle ponad minutę.
*Wynik:* prosi o PIN; na telefonie działa odcisk palca.

**63. Zgubiony telefon:** zmień hasło pracownika.
*Wynik:* jego urządzenie przestaje synchronizować.

**64. Kopia i przywracanie z programu** (Synchronizacja → Wersje i kopie).
Dodaj klienta po kopii, przywróć.
*Wynik:* opis zachowania w [README](../README.md), „Kopie na serwerze”.

**65. Próba przywrócenia na serwerze:** polecenia z README na bazie testowej.
*Po co:* kopia, której nie próbowano przywrócić, to tylko nadzieja.

## L. Na sam koniec

**66. Czyszczenie bazy testowej** (w Obwodzie TEST: Synchronizacja → Wersje i
kopie → Wyczyść; hasło do konta testowego). Wcześniej raz w kontenerze
polecenie z karty „Serwer testowy”. Czyszczenie
usuwa dane z serwera i ze wszystkich urządzeń.
*Wynik:* po potwierdzeniu i haśle baza jest pusta, konta zostają.

**67. Wróć na bazę główną.** *Wynik:* dane z testu 2 bez zmian.

## M. Import i łączenie punktów (1.2.0)

**68. Nowy protokół, „Wczytaj” → „Z Sonel PE6”.** *Wynik:* okno „Dane z pliku
PE6” z klientem, osobami i miernikiem; po „Importuj” są w protokole, a na
wydruku są świadectwa.

**69. „Wczytaj” → „Z MPI-520”, wybierz „Uzupełnię przy każdym obwodzie”.**
*Wynik:* punkty po kolei; dotknięcie prądu przechodzi do następnego.

**70. „Wczytaj” → `.val6` z pętlą i izolacją jednego obwodu, przeciągnij jeden
wiersz na drugi.** *Wynik:* jeden punkt z oboma wynikami; drugi import pliku go
nie dubluje.

**71. Nowy protokół, wczytaj `.val6` z pętlą i RCD.** *Wynik:* RCD to osobne
różnicówki bez Zs, obwody stoją osobno.

**72. „„name” ma fazy w osobnych punktach” → „Połącz w jeden”.** *Wynik:* jeden
punkt 3-fazowy z L1–L3, nic nie ginie.

**73. „⋯” → „Kilka punktów naraz” → Gniazdo, 3 sztuki, B16, RCD „Nowa” →
„Dodaj”.** *Wynik:* okno zostaje; na liście są 3 gniazda i różnicówka.

**74. Zaznacz 2–3 obwody: ustaw zabezpieczenie i pomieszczenie, potem „Usuń” i
„Cofnij”.** *Wynik:* zmiana we wszystkich punktach, pomiary zostają, „Cofnij”
przywraca.

**75. Na komputerze Ctrl+N i Ctrl+Shift+N na kroku „Pomiary”.** *Wynik:*
dodawanie punktów i seria.

**76. Wpisz punktowi Zs kilka razy większe niż u sąsiadów w obwodzie.**
*Wynik:* w panelu „Wynik nietypowy”; „Zostaw, zmierzyłem tak” je chowa.

**79. Nowy, pusty protokół → „Pomiary”.** *Wynik:* duże przyciski na start.

**82. Usuń kilka punktów nad różnicówką.** *Wynik:* różnicówka nie dostaje
„brak: izolacji”.

## N. Pomiary od nowa (1.5.0)

**83. Otwórz stary protokół z pomiarami (niepodpisany).** *Wynik:* widać drzewo;
punkty, które miały RCD i pętlę razem, są rozdzielone na różnicówkę i obwód, a
żaden odczyt nie zniknął.

**84. Kliknij niebieski pasek RCD, potem obwód.** *Wynik:* przy RCD tylko pola
różnicówki, przy obwodzie tylko wyłącznika.

**85. „+ Różnicówka”, potem „+ obwód tutaj”.** *Wynik:* obwód stoi pod nią.

**86. Przeciągnij obwód na pasek RCD, a potem na „Bez różnicówki” (telefon:
przytrzymaj).** *Wynik:* obwody zmieniają miejsce.

**87. Wczytaj plik z miernika, zaznacz kilka obwodów „Bez różnicówki” i użyj
„→ RCD1”.** *Wynik:* trafiają pod RCD1.

**88. Różnicówkę selektywną ustaw jako nadrzędną dla drugiej.** *Wynik:* druga
jest wcięta pod pierwszą.

**89. Przy obwodzie zaznacz „Z członem różnicowym (RCBO)” i wpisz czas.**
*Wynik:* jeden wiersz z wyłącznikiem i RCD.

**90. Dodaj rozdzielnicę RP1 i przenieś do niej różnicówkę.** *Wynik:* idzie
razem z obwodami.

**91. Utwórz PDF.** *Wynik:* przy obwodach „RCD1” (w skróconym „za RCD1”), te
same numery co w drzewie.

**92. Na drugim urządzeniu otwórz ten protokół po synchronizacji.** *Wynik:* to
samo drzewo.

## Jeśli masz mało czasu

Zrób co najmniej: 1, 4–6, 21–23, 40–42, 46, 47, 52–55, 64 i 67.

## O. Obwód i punkty (1.5.1)

93. Protokół z punktami o tym samym oznaczeniu (np. F1): jest jeden nagłówek
    obwodu z izolacją, a pod nim punkty.
94. „+ punkt”: wpisz Zs i Enter trzy razy. Powstają trzy punkty z kolejnymi
    nazwami i tym samym zabezpieczeniem.
95. Nagłówek obwodu: zmień B16 na B10. Zmieniają się wszystkie punkty.
96. Wpisz izolację w panelu obwodu: pojawia się raz, w nagłówku.
97. Po imporcie z miernika zaznacz kilka punktów i „Jeden obwód”. Żaden odczyt
    nie znika (sprawdź panel każdego punktu).
98. Usuń punkt, przy którym była wpisana izolacja: zostaje w obwodzie.
99. Przeciągnij nagłówek obwodu na różnicówkę: idą wszystkie punkty.
100. Otwórz protokół z importu, w którym „Pomiar 1/4” miał Zs i izolację: są
     dwie pozycje, „Izolacja 1/4” i „Pomiar 1/4” z samym Zs. Wartości te same.
101. Zaznacz izolację i kilka punktów, „Jeden obwód”: izolacja jest w nagłówku,
     punkty pod nią.
102. RCD1 z samym IΔ, RCD2 z czasem: przeciągnij RCD2 na RCD1 i wybierz
     „połącz”. Zostaje jedna z oboma wynikami, obwody pod nią.
103. Przeciągnij różnicówkę na drugą: program pyta, czy połączyć, czy ustawić
     za nią. Na „Bez różnicówki” wraca na górny poziom.
104. Po „Jeden obwód” albo połączeniu różnicówek dotknij „Cofnij”: wraca stan
     sprzed zmiany.
105. Puste kółko: obok wiersza jest powód, np. „brak izolacji L-N, N-PE” albo
     „brak zabezpieczenia”.
106. PDF z różnicówką mającą oba czasy: w kolumnie t RCD „19 / 16 (5×)”.
107. Panel obwodu i różnicówki: Producent → pojawiają się jego modele; „Własny”
     dodaje nowy i jest on do wyboru przy kolejnych punktach.
108. Wpisz Riso L-PE i dotknij „Uzupełnij puste”: L-N i N-PE dostają tę wartość.
109. Obwód z dwoma punktami bez pełnej izolacji: „brak izolacji” jest tylko w
     nagłówku obwodu, nie przy punktach.
110. Przeciągnij punkt na inny obwód (także z jednym punktem): tworzą jeden
     obwód. Ikona rozdzielenia przy punkcie wyjmuje go z obwodu.
111. Przy długim protokole dotknij „Różnicówka”, „Obwód” albo „obwód tutaj”:
     lista przewija się do nowej pozycji.

112. „Szybkie wpisywanie”: wpisz kilka wyników z rzędu, każdy zatwierdzając
     „Enter”. Każdy trafia do kolejnego punktu.
113. Gdy pętla jest kompletna, otwiera się od razu izolacja; przy wpisanym tylko
     L-PE pole dotyczy L-N i N-PE, a L-PE się nie zmienia.
114. „Szukaj punktu” i pozycja z listy braków przed PDF: schemat przewija się do
     punktu i pokazuje jego panel.
115. Zaznacz kilka obwodów → „Zabezpieczenie i producent”: zmienia się tylko to,
     co wybrano, we wszystkich punktach tych obwodów.
116. „Tylko braki”: zostają obwody i różnicówki z pustym kółkiem. „Następny
     brak” przechodzi po nich od góry i w kółko.
117. „Zwiń wszystko” i „Rozwiń wszystko”.
118. Szybkie wpisywanie RCD: czas, „Enter”, prąd, „Enter”, 5×IΔn, „Enter”.
119. Na komputerze dotknij punktu, potem ✕ w panelu po prawej. *Wynik:* panel
     znika, lista ma całą szerokość.
120. Strzałka przy różnicówce zwija jej obwody; „Następny brak” sam ją rozwija.
121. Na komputerze wpisz Zs wprost przy punkcie i naciśnij Enter. *Wynik:* kursor
     jest w polu niżej, ocena wiersza się zmienia.
122. Wpisz Riso w nagłówku obwodu, kliknij ikonę kopiowania w polu. *Wynik:*
     wszystkie pary przewodów mają ten wynik.
123. „Połącz izolacje” po imporcie z miernika: sprawdź propozycje, odznacz złe,
     połącz. *Wynik:* punkt stoi w obwodzie izolacji, ma nadal swoją różnicówkę;
     „Cofnij” przywraca.
124. Panel punktu z zaznaczonego obwodu → „Powiel obwód”; panel różnicówki →
     „Powiel z obwodami”. *Wynik:* kopia bez odczytów.
125. Przewiń długą listę. *Wynik:* „+ Obwód” i „Cofnij” są cały czas widoczne.
126. Wpisz trzycyfrowy wynik i raz naciśnij „Cofnij”. *Wynik:* znika cały wpis.
