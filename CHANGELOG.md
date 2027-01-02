# Zmiany

## 1.7.0

- Odczyty Zs, Riso i R PE można wpisywać wprost na liście (szeroki ekran);
  Enter przechodzi do pola niżej.
- „Połącz izolacje”: ekran par dla pomiarów izolacji bez punktów, z
  propozycjami po numerach z miernika albo po kolei.
- „+ Obwód”, „Cofnij” i liczniki zawsze widoczne; na telefonie „+ Obwód”
  i „Cofnij” na dole.
- Powielanie całego obwodu i różnicówki z obwodami, bez odczytów.
- Niższa góra ekranu; wpisywanie cofa się po jednym polu, nie po znaku.
- Znak TEST nie zasłania kosza; pasek RCD bez nazwy nadanej z urzędu.
- Łączenie izolacji z punktem nie gubi już różnicówki ani producenta.

## 1.6.1

- Panel po prawej można zwinąć przyciskiem ✕.
- Różnicówki można zwijać; zwinięta pokazuje liczbę obwodów i braków.

## 1.6.0

- Usunięty stary wygląd pomiarów: arkusz, listy, przełącznik „Drzewo” i okno
  „Wszystkie pola”. Zostaje jeden widok.
- Zaznaczonym obwodom można zmienić pomieszczenie albo je usunąć (z „Cofnij”).
- Ostrzeżenie o nietypowym wyniku jest w panelu punktu.
- „⋯” → „Kilka punktów naraz”.
- Poprawione Ctrl+N i Ctrl+Shift+N.

## 1.5.5

- Zaznaczonym obwodom można naraz ustawić charakterystykę, prąd, producenta i
  model.
- „Tylko braki”, „Następny brak” oraz zwijanie i rozwijanie wszystkich obwodów.
- Szybkie wpisywanie RCD ma czas przy 5×IΔn; „Enter” przechodzi przez trzy
  pola i dopiero potem do następnej różnicówki.
- Obwód przypisany do różnicówki nie pokazuje już „nie wiadomo, za którą”.

## 1.5.4

- Z panelu zniknęły „Stoi za”, „Zasilana z różnicówki nadrzędnej”, „To ta sama
  różnicówka co”, „Obwód (bezpiecznik)” i „Wszystkie pola”: to samo robi się na
  schemacie.
- Punkt upuszczony na obwód z jednym punktem łączy się z nim; ikona przy punkcie
  wyjmuje go z obwodu. „Bez różnicówki” jest widoczne zawsze.
- Budynek i piętro są w „Więcej”.
- Po dodaniu różnicówki albo obwodu lista przewija się do nowej pozycji.
- Szybkie wpisywanie: po „Enter” dało się wpisać tylko pierwszy wynik, reszta
  ginęła. Naprawione.
- Szybkie wpisywanie liczy braki tak jak schemat (także brakujące pary
  izolacji, które uzupełnia bez ruszania zmierzonych), samo przechodzi do
  badania z brakami, pokazuje liczniki i pozwala przejść po wszystkich.
- „Szukaj punktu” i lista braków przed PDF prowadzą do punktu na schemacie, nie
  do starego edytora.
- W widoku drzewa można zmienić układ sieci dla wszystkich punktów.
- Z menu w drzewie zniknęło „Zaznacz punkty”, które tam nic nie robiło.

## 1.5.3

- Łączenie różnicówek: w panelu różnicówki „To ta sama różnicówka co” (RCD2,
  RCD3) albo przeciągnięcie jednej na drugą. IΔ, czas i czas przy 5×IΔn
  trafiają do jednej, a obwody przechodzą pod nią. Gdy wyniki się różnią,
  program pyta, który zostaje.
- Po łączeniu i przenoszeniu jest przycisk „Cofnij”.
- Zaznaczać można też obwody stojące już za różnicówką.
- Sam pomiar izolacji da się wybrać w panelu punktu jako jego obwód.
- Nagłówek obwodu z miernika nazywa się jak jego izolacja („Obwód F1 ·
  Izolacja 1/2”), numer już nie znika.
- Każda liczba w drzewie ma podpis: „Riso” w nagłówku obwodu, „Zs” i „PE”
  przy punktach; kolumny to Pętla, Izolacja, Ciągłość.
- Różnicówka pokazuje osobno czas, czas przy 5×IΔn i IΔ; na wydruku oba
  czasy („19 / 16 (5×)”).
- Przy wierszu widać, czego brakuje (np. „brak izolacji L-N, N-PE”), a nad drzewem osobno liczbę obwodów,
  punktów i różnicówek.
- W panelu wróciły wybory producenta i modelu (wyłącznik i RCD), z „Własny” i
  wartościami użytymi wcześniej.
- W panelu wróciły też: układ sieci punktu, oznaczenie obwodu, własne
  zabezpieczenie, napięcie próby, SELV, PEN, uwagi, podpowiedzi nazw i
  pomieszczeń, „Uzupełnij puste” przy izolacji i dozwolona wartość Zs.
- W polach liczbowych nie da się wpisać liter.
- Punkt z obwodu o wspólnej izolacji nie pokazuje już „brak izolacji”: ocenia
  ją nagłówek obwodu.

## 1.5.2

- Po imporcie z miernika Zs i izolacja z tej samej komórki nie są już jednym
  punktem: izolacja ma własną pozycję obwodu („Izolacja 1/4”), pod którą
  przeciąga się punkty albo łączy je przyciskiem „Jeden obwód”.
- Już zaimportowane, niepodpisane protokoły rozdzielają się przy otwarciu.
  Dotyczy punktów „Pomiar x/y” bez oznaczenia obwodu; odczyty nie giną.

## 1.5.1

Jedna izolacja na bezpiecznik, wiele pomiarów Zs pod nim.

- W drzewie pod różnicówką stoi obwód (bezpiecznik): zabezpieczenie i
  izolacja raz, a pod nim punkty z własnym Zs i R PE.
- „+ punkt” otwiera wiersz: nazwa, Zs, R PE i Enter; kolejne wpisuje się
  jedno po drugim.
- Dotknięcie nagłówka obwodu edytuje zabezpieczenie, izolację i „Stoi za” dla
  wszystkich jego punktów; dotknięcie punktu tylko jego pomiary.
- Łączenie: zaznaczenie i „Jeden obwód”, przeciągnięcie na nagłówek obwodu
  albo wybór „Obwód (bezpiecznik)” w panelu punktu.
- Usunięcie punktu z jedynym odczytem izolacji nie kasuje go, tylko zostawia
  w obwodzie.

## 1.5.0

Pomiary od nowa: układ rozdzielnica → różnicówka → obwody.

- Drzewo zamiast arkusza jako widok pomiarów, na komputerze i telefonie. Dawne
  widoki (arkusz, listy) włącza wyłączenie przycisku „Drzewo”.
- Różnicówka to osobna pozycja ze swoim panelem; wyłącznik ma tylko swoje pola.
  RCBO to jeden wiersz z jednymi i drugimi.
- Różnicówka może stać za drugą (np. selektywna główna).
- „Stoi za”, przeciąganie na różnicówkę albo zaznaczenie kilku obwodów i
  przypisanie ich naraz (po imporcie z miernika).
- Kilka rozdzielnic w jednym protokole.
- Starsze protokoły przenoszą się przy otwarciu; odczyty nie giną. Podpisanych
  i zatwierdzonych program nie zmienia.
- PDF: numery RCD1, RCD2…, „za RCD1” przy obwodach i lista chronionych punktów.
- Usunięcie różnicówki zostawia obwody bez przypisania.

## 1.4.1

- „Wszystkie pola”: różnicówka ma osobną kartę obok wyłącznika, z wyborem
  „ten wyłącznik stoi za” (RCD1, RCD2…).
- Wiersz z samym badaniem RCD nie żąda pomiaru izolacji i po usunięciu innych
  punktów nie przejmuje ich izolacji.
- Szersza kolumna „RCD”: typ różnicówki się nie ucina.

## 1.4.0

- W arkuszu pole nowego punktu: nazwa i Enter, punkt dostaje zabezpieczenie
  i RCD poprzedniego.
- Nowa kolumna „RCD”; „Zab.” i „RCD” mają osobne okienka. Badania RCD są
  numerowane (RCD1, RCD2), obwody pokazują „za RCD1”, a wiersz badania nie ma
  już zabezpieczenia (także w PDF).
- Edycja połączeń: w okienku RCD przy badaniu zaznacza się wszystkie
  wyłączniki za tą różnicówką, a przy wyłączniku wybiera, za którą stoi.
- Prawy przycisk (i ⋮) na wierszu: przeniesienie, połączenie z wyższym,
  wypełnienie w dół, uwaga.
- Przy pomieszczeniu zmiana nazwy i „punkt tutaj”.
- Pusty protokół pokazuje, od czego zacząć.
- Telefon: zabezpieczenie i RCD na karcie punktu, pole nowego punktu pod listą.
- Import z miernika: gdy RCD ma tylko czas przy 5×IΔn, widać go w kolumnie
  czasu jako „5×: 16” (także na wydruku), a nie tylko w uwadze.

## 1.3.1

- Po połączeniu punktów pola w tabeli od razu pokazują przeniesione wyniki.
- Licencja: lata 2026–2027.

## 1.3.0

- Zaznaczanie punktów w tabeli (na telefonie: przytrzymanie) i jedna zmiana dla
  wszystkich: zabezpieczenie, RCD, pomieszczenie, połączenie, usunięcie.
- „Cofnij” po zmianie, usunięciu i połączeniu.
- Przeciągnięcie numeru wiersza na inny łączy punkty.
- Podpowiedź połączenia faz L1–L3 w jeden punkt.
- „+ Punkt”: szybkie dodawanie kilku punktów, RCD jako osobny punkt.

## 1.2.3

- Jeden pasek nad pomiarami; rzadsze działania w menu „⋯”.
- Braki w jednym przycisku „Do uzupełnienia”.
- Łączenie: wybór każdego różniącego się wyniku; izolacja L1–L3 się nie nadpisuje.
- `.pe6`: nazwa zabezpieczenia (np. G61) trafia do modelu, nie do oznaczenia.

## 1.2.2

- RCD i pętla zwarcia to osobne punkty po imporcie `.val6` i `.pe6`.
- Starsze protokoły: przycisk „Oddziel RCD od pętli”.
- Okno uzupełniania ma osobne części „Różnicówka (RCD)” i „Wyłącznik”.

## 1.2.1

- Punkty łączy się na liście pomiarów: „Łącz” i zaznaczenie wierszy (na PC też
  Ctrl+klik, na telefonie przytrzymanie).
- Okno zabezpieczeń: producent, model i typ RCD; przyciski się nie łamią.
- Po imporcie z miernika program pyta o typ RCD, bo plik `.val6` go nie ma.
- Import z PE6: przy izolacji mierzonej fazami w nazwie zostaje L1, L2, L3.

## 1.2.0

- Import z PE6 bierze też dane klienta, numer, nazwę, rodzaj badania, pogodę,
  daty, pomiarowca i sprawdzającego ze świadectwami, miernik ze świadectwem
  wzorcowania oraz wykaz aktów. Przed importem zaznacza się, co wziąć.
- „Połącz punkty…”: pętla, izolacja i RCD z osobnych komórek w jeden punkt;
  różne wyniki są pokazane przed połączeniem.
- Zabezpieczenia można uzupełniać po kolei, razem z oznaczeniem i nazwą punktu.

## 1.1.4

- `tools/serwer.sh`: jeden skrypt na jednej maszynie dla serwera głównego
  (pliki z gałęzi main) i testowego (pliki z gałęzi test).
- Dane testowe czyści się prosto z Obwodu TEST, bez bazy głównej.

## 1.1.3

- Główny pomiarowiec i sprawdzający synchronizują się między urządzeniami.
- Na bazie testowej jest przycisk czyszczenia danych testowych (hasło
  właściciela bazy głównej).
- Paragon: opakowanie „100 SZT” widać od razu jako sztuki; liczbę sztuk można
  wpisać w „Popraw”.
- PIN na komputerze: okno bez fokusu ponad minutę blokuje program.
- Kalendarz przy polu „Wydane dnia”.
- Instrukcja połączenia z Proxmoksem w programie.

## 1.1.2

Poprawki z pierwszych testów.

- Otwarte ekrany (karta klienta, zdjęcia, synchronizacja, magazyn, moduły z
  „Więcej”) odświeżają się same, gdy przyjdą zmiany z innego urządzenia.
- Zdjęcia z telefonu pojawiają się na komputerze bez zamykania ekranu.
- Logo synchronizuje się między urządzeniami.
- Lista pracowników odświeża się sama; zmiana uprawnień od razu zmienia to,
  co widać.
- „Jest dobrze” i „Przywróć” wysyłają się od razu. Odłożone wersje mają nazwy
  i można je odrzucić wszystkie naraz.
- PIN działa od razu po ustawieniu, bez ponownego uruchamiania.
- Telefon: plik (kopia, PDF) można zapisać w telefonie, nie tylko udostępnić.
- Czyszczenie: można wyczyścić same dane testowe (z bazy głównej).
- Paragon: „100 SZT” w nazwie liczy się jako 100 sztuk.
- Rozdzielnica: RCD bez przypisanych obwodów albo bez prądu różnicowego
  jest zgłaszana przed utworzeniem protokołu.
- Pomiarowcy i mierniki: po wpisaniu daty wydania termin ważności wylicza się
  sam.

## 1.1.1

- Hasła kont od 8 znaków (było 15).

## 1.1.0

- Druga, testowa wersja programu („Obwód TEST”): instaluje się obok głównej,
  ma własne dane, pomarańczową ikonę i własne aktualizacje.

## 1.0.1

- Nowa ikona programu (piorun w obwodzie z czterema węzłami).
- Nowe okna aktualizacji: ikona, z której wersji na którą, lista wszystkich
  zmian od Twojej wersji i etapy instalacji.
- Lista zmian nie urywa już zdań w połowie.
- Okno postępu pokazuje się od razu, także podczas kopii danych.
- Stare pobrane pliki aktualizacji są usuwane.

## 1.0.0

Pierwsze pełne wydanie.

- Licencja programu i ekran „Licencje” w Ustawieniach.
- Uzupełniona dokumentacja i lista testów (docs/TESTY.md).

## 0.80.0

Porządki w kodzie i szybkość przed wersją 1.0. Wygląd i działanie bez zmian.

- Synchronizacja czyta po edycji tylko to, co się zmieniło, więc duża baza
  nie powoduje już przycięć. Pierwsza synchronizacja jest szybsza.
- Warstwy kodu rozdzielone: dane nie znają ekranów, `core` nie zna modułów
  (pilnuje tego test). Podzielone karta klienta i szybkie wpisywanie.

## 0.79.0

Porządki w wyglądzie po przeglądzie wszystkich ekranów.

- Protokół na telefonie: sposoby wczytania punktów są w jednym menu „Wczytaj”.
- Edycja punktu na telefonie: najpierw wyniki z miernika, miejsce i symbol
  zwinięte na dole.
- Główny przycisk jest wszędzie w dolnym pasku (zlecenie, zakupy, aparat,
  rozdzielnica, punkt, zdjęcia, bazy danych).
- Listy na telefonie nie mają kosza. Usuwa się w środku: klienta w jego
  karcie, pozycję cennika w jej oknie. Usunięte z zakupów można cofnąć.
- Cennik: działania w nagłówku są podpisane.
- Paragon i puste ekrany mówią, co zrobić dalej.
- Poprawki: ucięty tytuł rozdzielnicy, łamany numer telefonu, kwoty w danych
  do faktury, okno kodu QR, oznaczenia aparatów w ciemnym motywie.

## 0.78.0

- Protokół: przycisk „Kod QR” pokazuje sam kod na ekranie i robi naklejkę PDF (90 × 50 mm) do rozdzielnicy.

## 0.77.0

- Faktury: przycisk „Faktura” w wycenie pokazuje dane do przepisania (dotknięcie kopiuje), rabat rozłożony na pozycje, pro forma w PDF i pole na numer wystawionej faktury. Obwód sam faktur nie wystawia i nie łączy się z KSeF.
- NIP przy kliencie-firmie, numer konta i zwolnienie z VAT w danych firmy, stawka „zw.” w wycenie.
- Przed wpisywaniem NIP i numerów faktur zaktualizuj wszystkie urządzenia: starsza wersja przy edycji mogłaby je wyczyścić.

## 0.76.0

- Kod QR na protokole (PDF pełny i skrócony): zwykły aparat pokazuje numer, datę, termin i wynik; skan w „Protokołach” otwiera cały protokół.
- Serwer na komputerze: losowe hasło zaczynające się od „-” przerywało jego przygotowanie (błąd z testów 0.74.0).

## 0.75.0

- Jeden przycisk „Zaktualizuj serwer”: kopia, pliki Obwodu, nowsze PocketBase i poprawki systemu.
- Wyłączniki „Pliki Obwodu same, co 10 minut” i „Poprawki systemu w nocy”.
- Zajętość dysku i rozmiar ostatniej kopii.
- Historia pokazuje też aktualizacje programu na tym urządzeniu.
- „Wyczyść wszystkie dane” (Wersje i kopie): po haśle właściciela i przepisaniu słowa czyści serwer i urządzenia; konta zostają, przed czyszczeniem powstaje kopia.
- Po aktualizacji uruchom w kontenerze jeszcze raz serwer-kopie.sh.

## 0.74.0

- Ekrany synchronizacji i serwera w układzie z makiet, z zakładkami: Synchronizacja, Serwer i Proxmox, Nowy serwer, Wersje i kopie.
- Synchronizacja: konto, „Zdjęcia tylko przez Wi-Fi”, blokada, urządzenia, „Poza domem”, skrót historii.
- Historia zmian: „Sprawdź”, zmiany połączone bez pytania i suma pobrań z magazynu przez kilka osób.
- Serwer: od kiedy działa, dane, konta, dziennik błędów, „Uruchom ponownie”.
- Wersje i kopie: „Co nowego”, aktualizacja PocketBase, plików i poprawek systemu, ustawienia kopii, „Kopia teraz”, sprawdzenie i przywrócenie kopii z programu (właściciel).
- Po aktualizacji uruchom w kontenerze jeszcze raz serwer-kopie.sh.

## 0.73.0

- „Nowy serwer”: jeden skrypt dla Proxmoxa (kontener, serwer, kopie, aktualizacje) i szukanie serwera w sieci domowej.
- „Serwer i Proxmox”: rozmiar danych i kopie na serwerze, „Kopia teraz”; start, restart, zatrzymanie, migawki i przydział kontenera przez token ograniczony do tego kontenera.
- Żeby widzieć stan kopii, uruchom w kontenerze jeszcze raz serwer-kopie.sh.
- Poprawione: po przywróceniu serwera przy kilku osobach urządzenie nie wysyła już cudzych zmian jako swoich (mogły zniknąć).
- Poprawione: po cofnięciu migawki urządzenia zauważają to i dosyłają swoje zmiany.
- Poprawione: próba przywrócenia na komputerze liczy wpisy z właściwej tabeli.
- Usunięte stare scalanie i przestarzałe testy.

## 0.72.0

- Synchronizacja po polach: program wysyła i pobiera pojedyncze zmiany (kolekcja „changes”). Dwie osoby mogą poprawiać ten sam dokument i nic nie ginie.
- Ekran synchronizacji: „Sprawdź” dla pola zmienionego na dwóch urządzeniach (przywróć albo „Jest dobrze”), liczba zmian czekających, ostrzeżenie o złym zegarze.
- „Historia zmian”: kto, kiedy i co zmienił.
- Na ekranie synchronizacji także wersja programu i kopie na urządzeniu.
- Serwer: starsze wersje programu nie mogą już nic zapisać. Zaktualizuj wszystkie urządzenia.
- Poprawione: odpowiedź prawdziwego serwera na paczkę zmian kończyła się błędem (0.71.0).
- Przy pierwszej synchronizacji program robi kopię bazy `przed-przelaczeniem.db`.

## 0.71.0

- Serwer: kolekcja „changes” (tylko dopisywanie, z uprawnieniami) i wysyłka paczkami. Program jeszcze z niej nie korzysta, synchronizacja działa jak dotąd.

## 0.70.0

- Przygotowanie nowej synchronizacji (etap 2): zegar hybrydowy, zmiany osobno dla każdego pola, oznaczanie „sprawdź”. Program jeszcze z tego nie korzysta, synchronizacja działa jak dotąd.

## 0.69.1

- Naprawiona kompilacja na Windows (odcisk palca tylko na Androidzie).
- Poprawiona próba przywracania kopii na GitHubie.

## 0.69.0

- Klucz logowania w magazynie kluczy systemu, nie w bazie (starsze logowanie przenosi się samo).
- PIN przy otwieraniu programu (Ustawienia → Zabezpieczenia), na telefonie także odcisk palca. Działa bez sieci.
- Nowe hasła od 15 znaków; dotychczasowe działają.
- Serwer: limit 10 prób logowania na minutę.
- Synchronizacja → „Urządzenia i hasło”: lista urządzeń, zmiana hasła i wylogowanie zgubionego (wylogowuje wszystkie urządzenia tej osoby).
- Adresy Tailscale (100.x i *.ts.net) działają po http.
- Po przywróceniu kopii serwera aplikacja sama przyjmuje stan z serwera; różnice trafiają do odłożonych zmian.

## 0.68.0

- Serwer na Proxmoksie: codzienne kopie (7 dziennych, 4 tygodniowe, 3 miesięczne), druga kopia poza serwerem, cotygodniowa próba przywrócenia i przywracanie (`tools/serwer-kopie.sh`).
- Serwer na komputerze: to samo w oknie „Serwer na tym komputerze”.
- Android: baza programu nie trafia już do kopii systemowej.

## 0.67.0

- **Skanowanie rozdzielnicy kamerą (telefon).** „Skanuj aparaty kamerą”: ustawiasz
  w ramce po jednym aparacie od lewej, program podpowiada rodzaj,
  charakterystykę, prąd, IΔn, producenta i serię, a Ty sprawdzasz i dodajesz.
  Obraz nie opuszcza telefonu. Typ RCD (AC, A, B) wybierasz sam.
  Nie sprawdzone na prawdziwej rozdzielnicy.
- Na wydruku protokołu jest „Zatwierdził” z nazwiskiem i datą.
- „Pozostałe pomiary”: każda wartość w osobnym polu i w osobnej linii wydruku,
  można dodać własną z jednostką.
- „Tylko moi klienci” pilnuje teraz serwer (wymaga zaktualizowanego serwera):
  nie wysyła cudzych klientów, ich dokumentów ani zdjęć. To, co urządzenie
  pobrało wcześniej, na nim zostaje. Klient założony przez pracownika przed tą
  wersją jest dla niego widoczny dopiero ze zleceniem.

## 0.66.0

- **Zatwierdzanie protokołu:** pomiarowiec oddaje do sprawdzenia, sprawdzający zatwierdza albo zwraca z uwagą. Zatwierdzonego nie da się zmienić ani usunąć w programie bez cofnięcia zatwierdzenia. Nowe uprawnienie „Zatwierdza i odblokowuje protokoły” (w istniejącej grupie trzeba je zaznaczyć).
- **Tylko moi klienci:** nowe uprawnienie ukrywa innych klientów, ich wyceny i protokoły. To porządek na ekranie, nie zabezpieczenie: dane nadal trafiają na urządzenie.
- Nowy ekran synchronizacji ze stanem na górze i nowy ekran aktualizacji.
- **Import `.pe6`:** pozostałe pomiary trafiają do „Pozostałych pomiarów” z nazwami kolumn z pliku. Jednostki trzeba sprawdzić, ocenę wpisać ręcznie.
- Serwer wymaga aktualizacji (blokada zatwierdzonych protokołów).

## 0.65.0

- **Pracownicy i uprawnienia:** dla każdego działu (klienci, wyceny, cennik, zlecenia, protokoły, rozdzielnice, magazyn, zakupy, płatności) można ustawić: brak, podgląd, edycja albo usuwanie.
- Grupy uprawnień, także gotowe: Pomiarowiec, Sprawdzający, Monter. Zmiana grupy zmienia uprawnienia jej członków.
- Uprawnienia jednej osoby mogą się różnić od grupy. Konto można zablokować.
- Serwer pilnuje tych samych uprawnień co program. Wymaga aktualizacji serwera. Dotychczasowi pracownicy zachowują stare prawa, dopóki nie zapiszesz ich od nowa.
- **Import `.pe6`:** wczytuje też uziemienia (instalacji i odgromowe) oraz izolację silników. Sprawdzone na danych testowych, nie na prawdziwym pliku z takimi pomiarami.

## 0.64.0

- Import `.pe6` wczytuje oględziny (załączniki 7) do kroku „Oględziny”.
- Wiersze z samą izolacją, RCD albo ciągłością nie wymagają już pętli zwarcia.
  Punkty wczytane wcześniej poprawia ponowny import tego samego pliku.
- Uziemienia z `.val6` trafiają do „Innych pomiarów”.
- Ocena w arkuszu mówi, czego brakuje, zamiast samego „brak pomiaru”.
- Zabezpieczenie można ustawić naraz wszystkim punktom, które go nie mają.
- Podwójne kliknięcie wiersza otwiera edycję punktu.

## 0.63.1

- Po odczycie z miernika przez USB duże ostrzeżenie: odczyt niesprawdzony,
  trzeba porównać wyniki (zwłaszcza RCD), a banki inne niż 1 nie są czytane.
  Czerwony pasek zostaje w protokole do potwierdzenia, a przed PDF program o
  tym przypomina.

## 0.63.0

- Osoby i miernik wybiera się w protokole zawsze, także gdy jest po jednej
  pozycji, oraz z paska nad pomiarami.
- Pętla L-N: nowe, nieobowiązkowe pole przy punkcie, z Ik i oceną ochrony
  przed prądem zwarciowym. W PDF osobna tabela, tylko gdy są wyniki.
- Import `.val6` wczytuje pomiary L-N.
- Linux: „Zapisz surowe dane z miernika” zapisuje pamięć pomiarów do pliku w
  Dokumenty/Obwod (bez numeru seryjnego miernika).

## 0.62.0

- Linux: pomiary można wczytać prosto z miernika Sonel MPI-520 kablem USB
  („Prosto z miernika” w protokole). Przełącznik miernika na MEM. Na razie:
  bank 1, pętla L-PE za RCD, RCD prądem pulsującym i izolacja przez
  UNI-Schuko; o pozostałych pomiarach program informuje.
- Import `.val6` wczytuje też czas i prąd zadziałania RCD z próby prądem
  pulsującym (wcześniej te pola zostawały puste).
- Import `.val6` mówi, ile pomiarów pętli L-N pominął (wcześniej ginęły po
  cichu).

## 0.61.1

- Świadectwa i załączniki można dodać jako PDF, nie tylko jako zdjęcie.
  Każda strona PDF trafia na osobną stronę protokołu.
- Osoby i mierniki dodaje się i edytuje w jednym oknie, z kalendarzem i
  skanem. Gwiazdka wskazuje, kto i który miernik wpisuje się do nowych
  protokołów.
- Każdy miernik może mieć własne świadectwo wzorcowania.

## 0.61.0

- Import punktów z protokołu Sonel PE6 (`.pe6`): pętla zwarcia, izolacja
  obwodów, RCD i ciągłość PE, z miejscami z drzewa obiektu.
- Schematy izolacji kabla, silnika, stycznika i transformatora, a do tego
  kolejność faz i instalacja odgromowa.
- Nowe instrukcje: oględziny, biegunowość i kolejność faz, instalacja
  odgromowa. „Jak zmierzyć” także w badaniach w kroku „Inne pomiary”.
- Animacje z makiet: płynący przewód pod napięciem i pulsujące sondy, ocena,
  która wyskakuje, pulsujące ostrzeżenie i rosnący pasek postępu.

## 0.60.0

- Charakterystyka zasilania i układ uziemienia: opis pod każdym polem (co to
  jest i skąd wziąć wartość) oraz podpowiedzi do wpisania jednym przyciskiem.
  Ze i Icc nie są podpowiadane — tylko z pomiaru.
- Kilku pomiarowców i sprawdzających: „Dodaj osobę” w „Danych do protokołów”,
  wybór w protokole. Dodatkowe osoby i mierniki synchronizują się.
- Do PDF dołączają się skany tylko tych osób i miernika, które są w protokole.
- „Dane do protokołów” na komputerze w trzech równych kolumnach.

## 0.59.0

- Seria punktów: podpowiedzi modeli zmieniają się razem z wybranym
  producentem, a model innego producenta się czyści.
- Szybkie wpisywanie: po „Dalej” i „Pomiń” kursor zostaje w polu wyniku, więc
  można od razu pisać kolejny odczyt.

## 0.58.0

Płynność (w wyglądzie i obsłudze nic się nie zmienia):

- Wpisywanie odczytów w tabeli pomiarów: zapis nadal po każdym znaku, a oceny
  i ostrzeżenia odświeżają się po 0,2 s przerwy w pisaniu.
- Protokoły nie są już czytane z bazy od nowa przy każdym przerysowaniu.
- Sprawdzenie, czy jest co wysłać na serwer, porównuje tylko to, co się
  zmieniło.
- Szybsze wyszukiwanie.

Porządek w kodzie: osiem dużych plików podzielonych na mniejsze.

## 0.57.0

Układy komputerowe na pozostałych ekranach. Telefon bez zmian.

- Rozdzielnica: rzędy jak na szynie, obwody za RCD w jednej ramce.
- Aparat, zlecenie, dodawanie z opisu, pozycja magazynu, paragon,
  synchronizacja, serwer i instrukcje pomiarów: kilka kolumn zamiast jednej.
- Szybkie wpisywanie: obok lista punktów, z przeskakiwaniem.
- Pracownicy i bazy danych: tabela i karty.
- Seria punktów: obok inne sposoby dodawania (przy szerokim oknie).
- Struktura obiektu: nowe budynki, piętra i pomieszczenia (także puste),
  przeciąganie punktów, pomieszczeń i pięter.

## 0.56.0

- Na komputerze klienci, wyceny, magazyn i zakupy są tabelami.
- Seria punktów zajmuje cały ekran i pokazuje, jakie punkty powstaną.
- Nowy ekran „Struktura obiektu” w protokole: budynki, piętra, pomieszczenia,
  zmiana nazwy i dodawanie serii w wybranym miejscu.

## 0.55.0

Szersze ekrany na komputerze, bliżej makiet. Telefon bez zmian.

- Protokół: menu kroków po lewej z licznikami, instrukcjami, wyceną i PDF.
- Dane i Podsumowanie w dwóch kolumnach; zasilanie obiektu w Danych, przy
  usterkach i brakach przyciski „Popraw” i „Uzupełnij”.
- Oględziny i Inne pomiary: lista po lewej, formularz obok. Zdjęcia: siatka
  i panel z opisem.
- Okno punktu w trzech kolumnach: punkt, zabezpieczenie, pomiary.
- Lista protokołów: filtry, tabela przeglądów i panel „Nowy protokół”.
- Wycena pomiarów, cennik, wycena i karta klienta w tabelach; punkty ze
  starego protokołu w trzech kolumnach; duży kalendarz zleceń.

## 0.54.1

- Pomiary na komputerze: arkusz na całą szerokość, z paskami badań (pętla, RCD, izolacja, PE), jednym paskiem przycisków i licznikiem punktów pod spodem.

## 0.54.0

- Serwer synchronizacji na komputerze (Linux i Windows): Konto → „Serwer na tym komputerze”. Działa, gdy program jest otwarty. Serwer na Proxmoksie działa jak dotąd.
- Telefon łączy się kodem QR: na komputerze „Połącz telefon”, na telefonie „Zeskanuj kod z komputera” i hasło.

## 0.53.0

- Oględziny: tryb po jednym pytaniu na ekranie (ikona u góry listy).
- Ostrzeżenie o nietypowym wyniku także dla RCD i izolacji.
- Rysunek: zdjęcie jako tło (aparat albo plik).
- Edycja punktu: podpowiedzi pod znakiem zapytania przy polach.
- „Nowy protokół” z karty klienta i rozdzielnicy też daje wybór: pusty, z poprzedniego, z zestawu.

## 0.52.0

- Własne zestawy punktów i mierniki synchronizują się między urządzeniami (pracownicy: po aktualizacji serwera).
- Telefon: powiadomienia o przeglądach, 14 dni przed terminem i w dniu terminu (włącza się w „Danych do protokołów”).
- Podpis klienta na całym ekranie.
- Załączniki tylko do jednego protokołu (obrazy, każdy na osobnej stronie PDF).

## 0.51.0
- Przy tworzeniu PDF wybór: pełny protokół albo skrócony (dane i orzeczenie, wyniki, oględziny, podpisy, zdjęcia i załączniki).
- Na telefonie przed wysłaniem można otworzyć podgląd PDF.

## 0.50.0
- Kable, silniki, aparaty i transformatory: na szerokim ekranie arkusz (wiersz na element, Enter i strzałki w dół i w górę).
- Zasilanie, metryka i inne formularze: zaznaczone wybory, na szerokim ekranie dwie kolumny.
- Rysunek: narzędzie „Punkt” stawia na szkicu numery punktów w kolorze oceny.

## 0.49.0
- Menu pomocy w protokole (ikona książki): instrukcje, „Jak wypełnić ten krok”, skróty klawiszowe, szukanie punktu, cofnięcie zmiany.
- Skróty: ? (lista), Ctrl+F (szukaj punktu), Ctrl+Z (cofnij zmianę w punktach i oględzinach), F1 z każdego kroku, 1/2/3 w oględzinach, Ctrl+Enter w szybkim wpisywaniu.
- Instrukcje: częste błędy i schemat pomiaru uziomu.

## 0.48.0
- Nowy protokół można zacząć jako pusty, z poprzedniego protokołu (klient, obiekt i punkty bez odczytów) albo z własnego zestawu punktów.
- „Zapisz jako zestaw” w pomiarach (menu ⋯); zestawy nie zawierają odczytów.
- Kilka mierników z numerem i terminem wzorcowania w danych do protokołów; wybór miernika w kroku Dane.
- Poziom „budynek” nad piętrem: w punkcie, serii, drzewie, liście, PDF i eksporcie punktów; przycisk „Budynek” (menu ⋯) ustawia go wielu punktom naraz.

## 0.47.0

- Dane klienta w protokole: pobierane z kartoteki, można je poprawić tylko w tym protokole albo zapisać w karcie klienta. PDF pokazuje dane z protokołu.

## 0.46.0

- Protokół w 6 krokach: Dane, Oględziny, Pomiary, Inne pomiary, Zdjęcia, Podsumowanie, z postępem przy nazwach i przyciskami Wstecz i Dalej.
- Podsumowanie: ocena z wyników, usterki, braki (kliknięcie prowadzi do miejsca), orzeczenie, podpis i PDF.
- Lista punktów ze starego protokołu do pliku CSV.
- „Zostaw, zmierzyłem tak” przy ostrzeżeniu o nietypowym wyniku.
- Skróty: Ctrl+1–6 (kroki), Ctrl+P (PDF).

## 0.45.0

- Szybkie wpisywanie od nowa: duże cyfry, własna klawiatura na telefonie, pasek z dopuszczalną wartością, przełączanie badania, cofanie do poprzedniego punktu.
- Arkusz na dużym ekranie: wszystkie pomiary punktu w jednym wierszu, Enter i strzałki chodzą po wierszach.
- Ostrzeżenie o nietypowym Zs (porównanie z sąsiednimi punktami i poprzednim badaniem). Nie zmienia oceny.
- „Ze starego protokołu”: przenosi punkty i zabezpieczenia bez odczytów.
- Skróty: Ctrl+N, Ctrl+Shift+N, Ctrl+D, F1.

## 0.44.0

- Wykaz norm w nowych protokołach uzupełniony o obowiązujące zmiany (A1, A11, A12, A13).

## 0.43.0

- Wycena pomiarów prosto z protokołu: ilości liczą się z wyników, ceny z cennika.

## 0.42.0

- Badania izolacji silników, styczników, wyłączników i transformatorów.

## 0.41.0

- Producent i model zabezpieczenia oraz RCD w punktach, serii, tabeli i PDF.

## 0.40.0

- Zabezpieczenia: wkładki gG (0,4 s i 5 s) oraz własne z podanym Ia.
- Linux: aktualizacja pobiera tylko zmienione pliki (od następnej wersji).

## 0.39.0

- Uziemienia: stan gruntu wybiera się pod uziomami, przy pogodzie.
- Uziom fundamentowy jako osobny rodzaj (Kp własne albo jak dla poziomego).
- Ciągłość PE: ocena po wpisaniu dopuszczalnej rezystancji.
- Instrukcje pomiaru uziemień i izolacji kabli.

## 0.38.0

- program na komputerze otwiera się w zmaksymalizowanym oknie
- uziemienia: wybierasz sposób wykonania uziomu i stan gruntu, a Kp wstawia się sam z tablicy (można go nadpisać)
- nowe badanie „Izolacja kabli”: 3, 4 lub 5 żył, pola na każdą parę, ocena i tabela w PDF
- przed otwarciem protokołu na drugim urządzeniu zaktualizuj aplikację

## 0.37.0

- „Dodaj badanie” → „Uziemienia”: tabela uziomów, R = RE × Kp liczone samo, ocena względem wartości wymaganej (Ra), wyniki i usterki w PDF
- nowy uziom przejmuje Kp i wartość wymaganą z poprzedniego; odczyt zostaje pusty
- przed otwarciem protokołu na drugim urządzeniu zaktualizuj aplikację

## 0.36.3

- oględziny i ocena stanu: każdy punkt w osobnej ramce z kolorem oceny
- izolacja: jeden pomiar na każdy bezpiecznik; zmiana oznaczenia (F1, F2…) sama dodaje albo przenosi pomiar, odczyty nie giną

## 0.36.2

- RCD i izolacja pokazują tylko punkty z pomiarem (np. 1 zamiast 6 po „Z opisu”); resztę włącza przełącznik
- tabela pomiarów ma kolumnę „Układ”: każdy punkt może mieć inny układ sieci
- świadectwo wzorcowania miernika można dodać w „Danych do protokołów”; daty wybiera się też z kalendarza
- „Dodaj badanie”: czytelniejsza lista
- szybkie wybory łamią się do kolejnych wierszy zamiast chować się za krawędzią

## 0.36.1

- układ sieci ustawia się przy pomiarze: w punkcie, w serii albo dla pomieszczenia i piętra (przycisk „Układ” w pomiarach); jeden protokół może mieć kilka układów, a PDF ma dla każdego osobną tabelę
- wykonawcy, uprawnienia, przyrząd i normy są w „Danych do protokołów”; w protokole jest tylko ich karta
- przed otwarciem protokołu na drugim urządzeniu zaktualizuj aplikację

## 0.36.0

- protokół → nowa zakładka „Badania” z przyciskiem „Dodaj badanie”: oględziny instalacji i odgromówki, ocena stanu technicznego, charakterystyka zasilania, metryka piorunochronu
- „Pozostałe: zgodne”, uwagi do punktów i własne punkty; niezgodności trafiają do orzeczenia i usterek w PDF
- terminy wzorcowania i uprawnień z ostrzeżeniem, rodzaj „po remoncie”, gotowe dopiski do orzeczenia i ograniczeń
- przed otwarciem protokołu na drugim urządzeniu zaktualizuj aplikację: starsza wersja gubi nowe badania przy zapisie

## 0.35.0

- szybkie wybory w protokole: „Z opisu” (miejsce, ile, co, zabezpieczenie, RCD), seria, edycja punktu, pogoda i odczyt izolacji
- „Z opisu”: cofanie i własne zestawy („Zapisz jako zestaw”)

## 0.34.0

- protokół → „Z opisu”: piszesz lub dyktujesz, np. „kuchnia 4 gniazda B16, rcd 30 mA”, lista powstaje od razu; działa bez internetu i bez AI
- przyjęte typowe zabezpieczenie i niezrozumiane słowa są zaznaczone
- zakładka „Dane”: zalecenia z wykrytych usterek jednym przyciskiem

## 0.32.0

- „Szybkie wpisywanie”: kolejne punkty bez wyniku, odczyt i Enter
- przed utworzeniem PDF lista braków; dotknięcie otwiera miejsce do poprawy
- obwody dostają same oznaczenia F1, F2…, więc dwa obwody B16 się nie mylą
- PDF sam wpisuje stwierdzone usterki z przyczyną
- instrukcje wykonania pomiarów ze schematami podłączenia i miejscem na własne zdjęcia (ikona książki w protokole i w szybkim wpisywaniu)

## 0.31.1

- seria: wybór, ile RCD zbadać i ile obwodów zmierzyć (izolacja), oraz typ RCD
- jeden wyłącznik i jeden obwód nie dają już osobnych pomiarów w każdym punkcie; kolumny „Badać” i „Mierzyć” oraz przełączniki w edytorze
- zmiana zabezpieczenia włącza pomiar izolacji, usunięcie punktu przenosi pomiar na następny
- ostrzeżenie o brakującym pomiarze izolacji lub badaniu RCD (ocena: niepełne dane)
- kolejne punkty same dostają następny numer w nazwie
- prąd zwarciowy Ik liczony z Zs (tabela, telefon, PDF)

## 0.31.0

- pomiary na PC: drzewo badań z liczbą punktów i błędów, ścieżka, wyjaśnienie negatywnej oceny pod tabelą
- przyciski „Powiel”, „Wypełnij w dół” (przenosi zabezpieczenie, nie odczyty) i „Uwaga” dla zaznaczonego punktu
- zdjęcia i rysunki w protokole: nowa zakładka, prosty edytor rysunków, strony w PDF, synchronizacja

## 0.30.0

- protokół: zakładki „Pomiary” i „Dane”
- pomiary: drzewo pięter i pomieszczeń oraz tabela do wpisywania (szeroki ekran)
- pomiary na telefonie: punkt po punkcie, przyciski „Poprzedni” i „Następny”
- seria punktów (odczyty zostają puste) i powielanie punktu bez wyników
- PDF numeruje punkty w kolejności drzewa
- poprawka: przy napięciu próby 250 V minimum 0,5 MΩ tylko dla obwodów SELV/PELV (nowy przełącznik), pozostałe 1 MΩ

## 0.29.2

- paragony: przekręcone słowa w nazwach są poprawiane ze słownika i z nazw z cennika (pod nazwą widać, co odczytał skaner)

## 0.29.1

- paragony: przekręcony nagłówek „PARAGON FISKALNY” nie dokleja się do pierwszej nazwy
- skanowanie na żywo: nazwa składana słowo po słowie z wielu odczytów

## 0.29.0

- paragony: skanowanie na żywo (Android) — aplikacja czyta kolejne klatki, porównuje odczyty i łączy długi paragon w jedną listę

## 0.28.2

- logowanie: klawiatura do adresu serwera i e-maila (bez spacji), przyciski „dalej” i „gotowe”
- wycena i PDF: dopisane koszty („z rabatem” i „bez rabatu”) w osobnej tabeli „Koszty dodatkowe”, nie w robociźnie
- paragony: tego samego dokumentu nie przyjmiesz drugi raz bez świadomego zaznaczenia
- paragony: lista przyjętych zakupów z usuwaniem oraz „Usuń ten odczyt”

## 0.28.1
- właściwa klawiatura we wszystkich polach: liczby, telefon, e-mail, adres serwera, data; wielkie litery w nazwiskach i adresach, przycisk szukania w wyszukiwarkach

## 0.28.0
- synchronizacja na żywo: serwer sam daje znać o zmianach; odłożone zmiany wchodzą zaraz po zamknięciu edycji
- koszt dopisany do wyceny stoi w tabeli „Robocizna” (bez rabatu albo z rabatem)
- godzinę wystarczy wpisać cyframi (1518 → 15:18), kod pocztowy sam dostaje kreskę
- adres na wsi: sam numer domu pokazuje się i prowadzi jako „Miejscowość numer”
- klawiatura e-mail przy adresach e-mail i cyfrowa przy NIP
- paragon: podgląd zeskanowanego zdjęcia i wyraźne ostrzeżenie o drugim przyjęciu tego samego zakupu
- rezerwacje widoczne w wycenie i w magazynie
- rozdzielnica: rzędy i drzewo w jednym widoku; wybrany prąd, producent i model są podświetlone

## 0.27.0
- nowe okno klienta: osoba lub firma, e-mail, ulica, kod pocztowy, miejscowość i uwagi; żadne pole nie jest wymagane
- „Zapisz i otwórz kartę” przy dodawaniu klienta z listy
- po aktualizacji warto zaktualizować wszystkie urządzenia: starsza wersja nie zna nowych pól i przy zapisie klienta je czyści

## 0.26.0
- „Dodaj koszt”: można wybrać robociznę, od której liczy się rabat; ostrzeżenie, gdy rabat nie ma od czego się liczyć
- zaliczki i płatności odejmują się od kwoty na dole wyceny i są na PDF („Pozostaje do zapłaty”)
- w polach liczbowych i telefonu nie da się wpisać liter; szersze okno klienta i pozostałe okna
- zlecenie: opis wykonanej pracy i zdjęcia (widoczne też w karcie klienta)
- paragon: lepszy odczyt, gdy skaner myli znaki; widać, czy kod jest już zapisany
- rozdzielnica: widok drzewa (aparaty pod swoim RCD) obok widoku rzędów

## 0.25.2
- cennik: nowe, szersze okno dodawania i edycji usługi oraz materiału: jednostki na przyciskach, cena netto obok brutto (VAT 23%), „Zapisz i dodaj następną”

## 0.25.1
- „Dodaj koszt” w wycenie dolicza koszt klientowi: osobna pozycja „Koszty dodatkowe”, widoczna na PDF, bez rabatu
- koszty wpisane wcześniej zostają jako własny wydatek (nie są doliczane)

## 0.25.0
- tworzenie PDF (protokół i wycena) pokazuje postęp w procentach, a program nie staje w tym czasie
- PDF protokołu powstaje szybciej (jedno rysowanie zamiast dwóch)
- wycena: kwoty (suma na dole i koszty zlecenia) wyrównane do prawej, koszt bez opisu ma nazwę „Koszt”
- porządki w kodzie: każdy moduł ma foldery data / ui / pdf, duże pliki podzielone na mniejsze

## 0.24.0
- dużo szybsze czytanie bazy: indeksy, pamięć odczytów, zapis w trybie WAL
- synchronizacja nie przelicza wszystkiego, gdy nic się nie zmieniło
- długie listy budują tylko widoczne wiersze
- animacje: przejścia ekranów, układanie list, uginające się kafelki, płynna kwota wyceny; wyłącznik w Ustawienia → Wygląd
- porządki w kodzie: jeden spis modułów, wspólne wybieranie z cennika

## 0.23.0
- ustawienia uporządkowane: Firma, Wygląd, Kopia zapasowa i Program (na komputerze w dwóch kolumnach)
- „Dane do protokołów” w Protokołach: wykonujący pomiary (E) i sprawdzający (D) ze skanami świadectw, logo i załączniki
- logo także na PDF wyceny
- konto i wybór bazy na ekranie Dziś, a na komputerze na dole menu
- przy pierwszym uruchomieniu logowanie do serwera (albo praca bez serwera)
- nowy wygląd wszystkich wyskakujących okien, na telefonie wysuwają się od dołu

## 0.22.0
- nowy wygląd: sześć motywów (Warsztat, Noc, Słońce, Czarny OLED, Miedź, Las), duże przyciski, większy tekst, zwarta lista
- ekran „Dziś”: następne zlecenie, szybkie działania i sprawy do załatwienia
- na telefonie pięć zakładek (reszta w „Więcej”), na komputerze menu z boku
- wycena i karta klienta w nowym układzie z paskiem przycisków na dole; na szerokim ekranie w dwóch kolumnach
- pracownicy: nowa lista kont, szkice do zatwierdzenia i strona konta

## 0.21.0
- podpis klienta pod wyceną (także na PDF); zmiana wyceny unieważnia podpis
- zysk na zleceniu: ceny zakupu materiałów i dopisane koszty, widoczne dla właściciela

## 0.20.1
- paragon: kwoty od tysiąca ze spacją, rabat pod pozycją, ceny netto rozpoznawane po sumie
- ostrzeżenie przed przyjęciem drugi raz tego samego zakupu
- w wycenie kod kartonu dodaje całe opakowanie
- aktualne komunikaty o aktualizacji serwera i opis w README

## 0.20.0
- paragon albo faktura: odczyt ze zdjęcia na telefonie (albo z wklejonego tekstu), sprawdzenie sum, podobne pozycje i przyjęcie na magazyn
- wiele kodów na jeden materiał, także karton (kod*100)

## 0.19.0
- pierwsze konto właściciela można założyć w programie (albo jak dotąd przy tworzeniu serwera)

## 0.18.0
- zakupy pokazują, ile jest na stanie
- minimum w magazynie dla każdego materiału i ostrzeżenie „Trzeba dokupić” z dopisaniem na listę
- kupione z listy ogólnej można od razu przyjąć na magazyn

## 0.17.2
- dane testowe na tym samym serwerze: tools/serwer-testowy.sh (osobny katalog danych, port 8091)
- w bazie testowej adres serwera sam się podpowiada

## 0.17.1
- magazyn: cofanie rezerwacji (całej albo części) przy materiale i na karcie klienta

## 0.17.0
- magazyn (w Zakupach): przyjęcia, wydania, rezerwacje, stan po przeliczeniu i historia
- wycena: rezerwacja materiałów w magazynie
- karta klienta: co wydano i zarezerwowano z magazynu

## 0.16.0
- kilka baz danych na urządzeniu: główna i testowe, z paskiem pokazującym włączoną
- ostrzeżenie po włączeniu bazy testowej i przy starcie na niej
- wpłaty i zlecenia wysyłają się na serwer od razu, a nie co 2 minuty

## 0.15.0
- kalendarz zleceń: nowa zakładka Zlecenia, zaległe, zlecenia na karcie klienta
- zlecenie przydzielone pracownikowi widzi tylko on i właściciel
- wycena pracownika to szkic bez rabatu; zatwierdza właściciel
- na telefonie ustawienia otwiera ikona na ekranie Zleceń

## 0.14.1
- klient: sprawdzanie formatu numeru telefonu

## 0.14.0
- karta klienta: przyciski „Zadzwoń” (telefon) i „Prowadź”
- zaliczki i płatności pod wyceną, widoczne tylko dla właściciela
- przypomnienia o przeglądach: lista w Protokołach i licznik przy zakładce
- data następnego badania jednym przyciskiem: za rok albo za 5 lat

## 0.13.0
- import pomiarów z Sonel MPI-520 (plik .val6): Zs, RCD i izolacja trafiają do protokołu

## 0.12.3
- czytelniejszy opis po zeskanowaniu kodu QR: obwody pod różnicówkami, z odstępami

## 0.12.2
- podpis: duże pole także przy telefonie trzymanym poziomo i przy otwartej klawiaturze

## 0.12.1
- Linux z kartą NVIDIA: okno przez XWayland, żeby obraz nie znikał przy starcie i zmianie rozmiaru

## 0.12.0
- naklejka na drzwiczki rozdzielnicy (PDF A4, A5, A6): tabelka aparatów i kod QR z opisem
- podpis klienta na ekranie pod protokołem, drukowany w PDF
- po zmianie protokołu podpis traci ważność i trzeba podpisać ponownie
- dopiski prawne na naklejce i przy podpisie (kontrola co 5 lat, test RCD, informacja RODO)

## 0.11.2
- ogranicznik przepięć nie ma już pola prądu znamionowego

## 0.11.1
- aparat w rozdzielnicy: producent i model
- klasa ogranicznika przepięć (T1, T2, T3 / B, C, D)
- przewód wybierany z listy zależnej od liczby biegunów, także aluminium
- stare instalacje bez osobnego PE (PEN): w rozdzielnicy, w obwodzie i w PDF protokołu

## 0.11.0
- rozdzielnice klienta: rzędy, aparaty, RCD z typem, przypisanie obwodów, zdjęcia
- protokół może wczytać obwody z rozdzielnicy
- typ RCD B+ w obwodzie

## 0.10.2
- serwer z włączoną autoaktualizacją sprawdza nowe wydanie co 10 minut (uruchom raz jeszcze serwer-auto.sh)
- wybór klienta z wyszukiwarką w wycenie, protokole i zakupach
- nowego klienta można dodać przy wyborze, a wybranego odpiąć

## 0.10.1
- usuwanie wyceny i protokołu z otwartego dokumentu i z karty klienta
- wybór z cennika w wycenie podzielony na usługi i materiały
- daty na listach wycen i protokołów
- jaśniejsze ostrzeżenie przy usuwaniu klienta

## 0.10.0
- karta klienta: nowy protokół, wycena i zakupy z jednego miejsca
- historia protokołów, wycen i kupionych materiałów z datami
- opisy prac z datą i zdjęcia z danego dnia na karcie klienta
- zmiany w różnych obwodach i pozycjach z dwóch urządzeń łączą się
- ostrzeżenie, gdy ktoś inny edytuje ten sam dokument
- ostrzeżenie o pracy na lokalnej kopii bez połączenia
- wyraźny pasek, gdy jakaś wersja została odłożona
- po aktualizacji programu zaktualizuj serwer (konto.sh)

## 0.9.0
- przy dodawaniu z cennika widać ilość każdej pozycji, można odejmować
- jednostki wybierane z listy
- cena sprzedaży liczona z ceny zakupu i narzutu
- skanowanie kodów aparatem na telefonie, czytnik USB na komputerze

## 0.8.0
- lista zakupów: ogólna i dla klientów, dodawanie ręczne, z cennika i z wyceny
- po aktualizacji programu zaktualizuj serwer (konto.sh)

## 0.7.0
- protokół w układzie jak w PE6: strona tytułowa, orzeczenie, wyniki, legenda,
  kryteria, akty prawne, załączniki, informacje, statystyki, terminy, spis treści
- własne logo i załączniki (uprawnienia, świadectwa wzorcowania)
- wyłącznik przy obwodzie, rodzaj instalacji, uwagi i ograniczenia

## 0.6.0
- protokół PDF w układzie jak z programów Sonel PE: strona tytułowa, osobne
  tabele badań z legendą, kryteriami i normami
- izolacja dla każdej pary żył, obwody 1- i 3-fazowe
- symbol, pomieszczenie, typ RCD, przycisk TEST, napięcie dotykowe
- numer protokołu, rodzaj badania, dozór, warunki, następne badanie
- ekran nie gaśnie podczas pobierania aktualizacji, a przerwane pobieranie
  wznawia się samo

## 0.5.0
- protokoły pomiarów: obwody, ocena pętli zwarcia, izolacji i RCD, PDF
- przywracanie kopii bazy na telefonie i komputerze
- pracownicy mogą zapisywać protokoły po aktualizacji serwera

## 0.4.0
- synchronizacja po każdej zmianie, z paskiem stanu i wyłącznikiem
- 10 lub więcej usunięć naraz czeka na potwierdzenie
- codzienna kopia bazy przed przyjęciem zmian z serwera (7 ostatnich)

## 0.3.2
- okno aktualizacji pokazuje etap i postęp pobierania

## 0.3.1
- serwer może aktualizować się sam (tools/serwer-auto.sh)

## 0.3.0
- zdjęcia instalacji przy kliencie, z podziałem na pomieszczenia i opisem
- seria zdjęć aparatem na telefonie, synchronizacja przez własny serwer
- po aktualizacji programu zaktualizuj serwer (konto.sh)

## 0.2.1
- pracownicy i uprawnienia w programie (tylko właściciel)
- pracownikowi można pozwolić na zmianę cennika i usuwanie
- skrypt tworzący klucz podpisu Androida
- po aktualizacji programu zaktualizuj serwer (konto.sh)

## 0.2.0
- synchronizacja z własnym serwerem PocketBase i logowanie
- role: właściciel, pracownik, tylko podgląd
- przy konflikcie obowiązuje serwer, a Twoją wersję można przywrócić
- po aktualizacji baza zmienia format: starsza wersja programu jej nie otworzy

## 0.1.4
- poprawiony błąd 403 przy sprawdzaniu aktualizacji

## 0.1.3
- tryb ciemny (Ustawienia: System, Jasny, Ciemny)
- sprawdzanie i instalowanie aktualizacji z GitHuba
- wersja na Windowsa

## 0.1.2
- gotowe pliki programu w zakładce Releases
- instrukcja w README
- poprawione budowanie APK na GitHubie
- instrukcja serwera: instalacja przez community-scripts

## 0.1.1
- instrukcja serwera danych i skrypt instalujący PocketBase

## 0.1.0
- klienci, cennik usług i materiałów, wyceny z PDF, kopia zapasowa
