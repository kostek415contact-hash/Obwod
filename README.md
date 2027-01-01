# Obwód

<img src="assets/icon/obwod.png" alt="Ikona Obwód" width="128">

Program dla elektryka na Androida, Linuksa i Windowsa: klienci, zlecenia i płatności,
cennik i wyceny w PDF, zakupy i magazyn, rozdzielnice i protokoły pomiarów.

**[Pobierz z Releases](https://github.com/kostek415contact-hash/Obwod/releases)** ·
[Zmiany](CHANGELOG.md) · [Plan prac](ROADMAP.md) · [Serwer danych](docs/SERWER.md) ·
[Lista testów](docs/TESTY.md) · [Licencja](LICENSE)

> Synchronizacja telefonu i komputera działa przez własny serwer: [docs/SERWER.md](docs/SERWER.md).

## Wersja główna i testowa

- **Obwód** powstaje z gałęzi `main`. To na nim pracujesz.
- **Obwód TEST** powstaje z gałęzi `test`. Instaluje się obok, ma własne dane,
  pomarańczową ikonę i sam się aktualizuje. Pobierzesz go z wydania
  [testowa](https://github.com/kostek415contact-hash/Obwod/releases/tag/testowa).
  Łącz go tylko z testową bazą na serwerze.

Nowość trafia najpierw na `test`, a po sprawdzeniu na `main`. Pracujesz cały
czas na lokalnej gałęzi `main`:

```sh
git push origin main:test   # wydanie testowe
git push                    # po sprawdzeniu: to samo jako wydanie główne
```

## Instalacja na telefonie (Android)
1. Na telefonie otwórz Releases i pobierz plik `.apk` z najnowszego wydania.
2. Otwórz go. Android poprosi o zgodę na instalowanie aplikacji z tego źródła (przeglądarki).
3. Zainstaluj.

Plik z dopiskiem `TESTOWY` jest tylko do wypróbowania. Kolejnej wersji nie da się
zainstalować na nim bez odinstalowania, co **usuwa dane**. Przed prawdziwą pracą
ustaw [klucz podpisu](#klucz-podpisu-androida).

## Instalacja na Linuksie
Pobierz `obwod-WERSJA-linux.tar.gz` i w katalogu z plikiem wpisz (podstaw numer wersji):

```
tar xzf obwod-WERSJA-linux.tar.gz
sh bundle/install.sh
```

Program pojawi się w menu jako **Obwód**. Aktualizacja to te same dwa polecenia
dla nowego pliku; dane zostają.

## Instalacja na Windowsie
Pobierz `obwod-WERSJA-windows-setup.exe` i uruchom. Instalator nie jest podpisany,
więc Windows może pokazać ostrzeżenie SmartScreen: **Więcej informacji → Uruchom mimo to**.
Rób tak tylko dla pliku pobranego z Releases tego repozytorium.

## Aktualizacje
Program przy starcie sprawdza, czy w Releases jest nowsza wersja, i pyta o instalację
(wyłącznik i przycisk ręczny są w Ustawieniach). Przed instalacją zapisuje kopię bazy
`przed-aktualizacja.db` obok bazy.

- Wersje starsze niż 0.1.3 trzeba raz zaktualizować ręcznie.
- Android: wymaga [klucza podpisu](#klucz-podpisu-androida). System poprosi o zgodę na
  instalowanie z aplikacji Obwód i o potwierdzenie.
- Linux: działa po instalacji przez `install.sh`. Od wersji 0.40.0 aktualizacja
  pobiera tylko zmienione pliki, a gdy to się nie uda, całą paczkę.

## Pierwsze kroki
Na telefonie na dole są: Dziś, Wyceny, Klienci, Zakupy i Więcej (zlecenia,
protokoły, cennik, magazyn i ustawienia). Konto i wybór bazy są na ekranie Dziś,
a na komputerze na dole menu z boku. Przy pierwszym uruchomieniu program prosi
o zalogowanie do serwera; można też pracować bez serwera.

1. **Ustawienia → Firma:** wpisz dane firmy, pojawią się na PDF. Logo, podpisy
   uprawnień i załączniki dodasz w **Protokoły → Dane do protokołów**.
2. **Cennik:** dodaj pozycje ręcznie albo użyj ikony schowka. Jeden wiersz to
   `nazwa;jednostka;cena`, np. `Punkt gniazdowy;szt.;100,00`. Można też wkleić
   komórki z tabeli.
3. **Klienci:** dodaj klienta (można też od razu przy wycenie).
4. **Wyceny → Nowa wycena:** wybierz klienta, dodaj pozycje, ustaw rabat na
   robociznę i VAT, potem **PDF**. Na telefonie otworzy się udostępnianie,
   na komputerze plik zapisze się w `Dokumenty/Obwod`.

Zapisana wycena zachowuje swoje ceny, nawet gdy zmienisz cennik.

## Zlecenia i płatności
**Kalendarz** trzyma terminy i przypomina o przeglądach. Zaliczki i wpłaty
dopisujesz przy wycenie. Na karcie klienta widać wcześniejsze prace, zdjęcia,
protokoły i zakupy.

## Zakupy i magazyn
**Zakupy** to lista ogólna i osobne listy dla klientów. Przycisk magazynu otwiera
stany: przyjęcia, wydania i rezerwacje (rezerwację można cofnąć). Ustaw minimum
przy materiale, a program przypomni, że trzeba go dokupić.

**Magazyn → Paragon / faktura:** na telefonie zrób zdjęcie, na komputerze wklej
tekst. Zanim cokolwiek trafi na stan, sprawdź pozycje, ilości, jednostki
i przełącznik **brutto / netto** (program liczy VAT 23%). Odczyt ze zdjęcia bywa
niedokładny. Jeden materiał może mieć wiele kodów rozdzielonych `;`, a `kod*100`
oznacza karton po 100.

## Rozdzielnice
Opis obwodów, zdjęcia, naklejka na drzwiczki z kodem QR i wczytanie obwodów
do protokołu.

**Skanowanie kamerą** (telefon): „Skanuj aparaty kamerą”, po jednym aparacie od
lewej. Program podpowiada, co odczytał z napisów; sprawdź przed dodaniem. Typ
RCD to symbol, więc wybierasz go sam.

**Uprawnienie „tylko moi klienci”:** serwer wysyła pracownikowi tylko klientów z
jego zleceń i tych, których sam założył. To, co urządzenie pobrało wcześniej,
na nim zostaje.

## Zdjęcia instalacji
**Klienci → ikona aparatu** przy kliencie (albo przy wycenie). Wybierz pomieszczenie
i rób zdjęcia jedno po drugim, cofnięcie w aparacie kończy serię. Zdjęcia trafiają
na serwer przy synchronizacji. Bez serwera są tylko na tym urządzeniu.

## Protokoły pomiarów
Wyniki wpisujesz ręcznie, program ocenia je według kryteriów wydrukowanych na
PDF (pętla zwarcia, izolacja, RCD). Ocenę zawsze sprawdź sam: program nie
zastępuje osoby z uprawnieniami.

**Zatwierdzanie:** w kroku „Podsumowanie” pomiarowiec wybiera „Oddaj do
sprawdzenia”, a osoba z uprawnieniem zatwierdza albo zwraca do poprawy.
Zatwierdzony protokół można tylko oglądać i drukować.

## Pracownicy i uprawnienia
**Więcej → Pracownicy** (tylko właściciel, po zalogowaniu do
serwera). Załóż grupy albo dodaj gotowe, potem przypisz je pracownikom. Dla
każdego działu wybierasz: brak, podgląd, edycja albo usuwanie.

## Synchronizacja

Serwer może stać na tym komputerze albo na Proxmoksie ([docs/SERWER.md](docs/SERWER.md)).

**Na komputerze** (Linux, Windows): Konto → „Serwer na tym komputerze” →
„Pobierz i uruchom” (raz potrzebny internet), potem „Utwórz pierwsze konto
właściciela”. Serwer działa tylko przy włączonym komputerze i otwartym
programie. Jego dane leżą w katalogu pokazanym w tym oknie; skopiuj go czasem na
inny dysk. Portu 8090 nie przekierowuj na routerze — poza domem używaj VPN.

**Telefon:** na komputerze „Połącz telefon (kod QR)”, na telefonie przy
logowaniu „Zeskanuj kod z komputera” i wpisz hasło. Kod zawiera tylko adres i
e-mail.

Pierwsze konto właściciela na nowym serwerze zakłada się na ekranie logowania.
Obok bazy głównej można trzymać testową: [docs/SERWER.md](docs/SERWER.md).
Po zalogowaniu program sam wysyła zmiany kilka sekund po edycji i pobiera cudze
(na żywo i co minutę). Stan pokazuje pasek na dole. Każde pole synchronizuje się
osobno: nowsza zmiana wygrywa, a gdy dwie osoby bez wiedzy o sobie zmieniły to
samo pole, ekran synchronizacji pokazuje obie wartości w „Sprawdź”. Kto i co
zmienił, widać w „Historii zmian”. Serwer zmiany tylko dopisuje.
Od 0.72.0 starsze wersje programu nie mogą już nic zapisać na serwerze —
zaktualizuj wszystkie urządzenia. Gdy 10 lub więcej rekordów ma zostać
usuniętych naraz, program czeka na potwierdzenie. Przed przyjęciem zmian z serwera
robi raz dziennie kopię bazy i trzyma 7 ostatnich (folder `kopie` obok bazy).

## Serwer z poziomu programu

Właściciel z zakładki **Wersje i kopie** może zaktualizować serwer (PocketBase,
pliki Obwodu, poprawki systemu), ustawić i sprawdzić kopie oraz przywrócić
wybraną. Program tylko zapisuje prośbę, a skrypt na serwerze co minutę wykonuje
wyłącznie czynności ze swojej listy.

**Synchronizacja → Nowy serwer:** polecenie dla Proxmoxa, szukanie serwera w
sieci domowej i pierwsze konto. **Serwer i Proxmox** (właściciel): rozmiar danych,
kopie, „Kopia teraz”, a po wklejeniu kodu z Proxmoxa także start, restart,
migawki i przydział kontenera ([docs/SERWER.md](docs/SERWER.md)).

## Faktury, kody QR i import
- **Dane do faktury** (przy wycenie) przygotowują dane i pro formę. Program nie
  wystawia faktur i nic nie wysyła do KSeF.
- **Kod QR protokołu** otwiera go na drugim urządzeniu: w Protokołach zeskanuj
  kod z pola szukania.
- **Import** punktów z plików Sonel PE6 (`.pe6`) i MPI-520 (`.val6`). Odczyt z
  miernika przez USB nie został sprawdzony na prawdziwym urządzeniu: porównaj
  każdy wynik z ekranem miernika.

## Zabezpieczenia

- **PIN:** Ustawienia → Zabezpieczenia. Program prosi o niego przy otwarciu i po
  minucie w tle; działa bez sieci. Nie szyfruje bazy. Zapomniany PIN zdejmiesz
  hasłem do serwera.
- **Klucz logowania** leży w magazynie kluczy systemu (na Linuksie portfel
  KWallet lub GNOME Keyring; bez niego zostaje w bazie).
- **Hasła** od 15 znaków, serwer przyjmuje 10 prób logowania na minutę.
- **Zgubiony telefon:** Synchronizacja → Urządzenia i hasło. Nowe hasło
  wylogowuje wszystkie urządzenia tej osoby; dane już pobrane zostają na
  telefonie, więc ustaw PIN.
- Po `http` program łączy się tylko w sieci domowej i przez VPN (także
  Tailscale). Portu serwera nie przekierowuj na routerze.

## Kopie na serwerze

**Proxmox** (w kontenerze z PocketBase; nowa instalacja włącza to sama):

```
curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/serwer-kopie.sh | sh
```

Codziennie około 2:30 powstaje kopia bazy i zdjęć (także bazy testowej) w
`/opt/obwod-kopie`: 7 dziennych, 4 tygodniowe, 3 miesięczne. Raz w tygodniu
serwer sam rozpakowuje ostatnią kopię i uruchamia ją na osobnym porcie.

Druga kopia poza serwerem (bez niej awaria dysku zabiera wszystko):

```
obwod-kopia druga uzytkownik@192.168.1.20:kopie-obwodu   # drugi komputer z SSH
obwod-kopia druga /mnt/dysk                              # albo podmontowany dysk
obwod-kopia teraz
```

Przy drugim komputerze polecenie wypisze klucz, który dopisujesz tam do
`~/.ssh/authorized_keys` (na Fedorze: `sudo systemctl enable --now sshd`).
W kopiach są dane klientów i skróty haseł, więc trzymaj je tylko u siebie.

```
obwod-kopia stan                  # kiedy ostatnia, czy druga i próba się udały
obwod-kopia lista
obwod-kopia przywroc PLIK         # obecne dane są odkładane obok, nie kasowane
```

Po przywróceniu urządzenia przy następnej synchronizacji dosyłają wszystkie
swoje zmiany od nowa, więc to, co na nich jest (także usunięcia), nie cofa się.
Kopia ratuje dane, gdy przepadnie serwer albo urządzenia. Wracają też konta i
hasła z dnia kopii.

**Sprawdź przywracanie na bazie testowej:** włącz w aplikacji bazę testową,
dodaj klienta „Próba” i zsynchronizuj. W kontenerze `obwod-kopia teraz`. Dodaj
klienta „Po kopii”, zsynchronizuj i zamknij aplikację. Potem:

```
obwod-kopia przywroc /opt/obwod-kopie/testowa/dzienne/obwod-DATA.tar.gz
```

W panelu serwera (`/_/`, kolekcja `changes`) jest „Próba”, nie ma „Po kopii”.
Po otwarciu aplikacji „Po kopii” zostaje wysłana od nowa. Baza główna zostaje
nietknięta.

**Serwer na komputerze:** kopie robi program (okno „Serwer na tym komputerze”).

## Kopia zapasowa
**Ustawienia → Kopia zapasowa → Zrób kopię zapasową bazy.** Na telefonie wyślij ją poza telefon.

**Ustawienia → Kopia zapasowa → Przywróć kopię** działa na telefonie i komputerze. Po
przywróceniu przy różnicach z serwerem wygrywa serwer, a wersję z kopii
znajdziesz w „Odłożonych zmianach” na ekranie synchronizacji.

## Klucz podpisu Androida
Bez niego telefon **nie aktualizuje się sam**. Klucz tworzy się raz, na komputerze,
w katalogu projektu:

```
sh tools/klucz-androida.sh
```

Skrypt zapisze klucz w `~/obwod-klucz` i wpisze sekrety na GitHubie (jeśli masz
zalogowane `gh`) albo powie, co wkleić. **Zrób kopię tego folderu i nie dodawaj go
do repozytorium.** Klucz działa od następnej nowej wersji. Wersję `TESTOWY` na
telefonie trzeba raz odinstalować (najpierw zsynchronizuj dane).

## Nowe wydanie
GitHub buduje program po każdym wysłaniu zmian do `main`. Wydanie w Releases
powstaje, gdy wersja w `pubspec.yaml` jest nowa. Przebieg widać w zakładce **Actions**.

## Kod
- `lib/app`: składa moduły w całość (dane programu i lista baz).
- `lib/core`: wspólne rzeczy (`data` baza, `ui` wygląd i elementy, `util`
  kwoty, daty, pliki). Nie zna modułów, czego pilnuje test.
- `lib/modules/<moduł>`: `data` (dane i logika), `ui` (ekrany), `pdf`
  (dokumenty). Dane i PDF nie importują ekranów.
- `lib/shell`: menu i spis modułów; nowy moduł to jeden wpis w `modules.dart`.

Testy: `flutter test`.

## Licencja
Wszelkie prawa zastrzeżone, szczegóły w [LICENSE](LICENSE). Czcionka DejaVu ma
[własną licencję](assets/fonts/LICENSE-DejaVu.txt), a licencje bibliotek są w
programie: Ustawienia → Program → Licencje.
