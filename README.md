# Obwód

<img src="assets/icon/obwod.png" alt="Ikona Obwód" width="128">

Program dla elektryka na Androida, Linuksa i Windowsa: klienci, cennik, wyceny w PDF.

**[Pobierz z Releases](https://github.com/kostek415contact-hash/Obwod/releases)** ·
[Zmiany](CHANGELOG.md) · [Plan prac](ROADMAP.md) · [Serwer danych](docs/SERWER.md)

> Synchronizacja telefonu i komputera działa przez własny serwer: [docs/SERWER.md](docs/SERWER.md).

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
- Linux: działa po instalacji przez `install.sh`.

## Pierwsze kroki
1. **Ustawienia:** wpisz dane firmy, pojawią się na PDF.
2. **Cennik:** dodaj pozycje ręcznie albo użyj ikony schowka. Jeden wiersz to
   `nazwa;jednostka;cena`, np. `Punkt gniazdowy;szt.;100,00`. Można też wkleić
   komórki z tabeli.
3. **Klienci:** dodaj klienta (można też od razu przy wycenie).
4. **Wyceny → Nowa wycena:** wybierz klienta, dodaj pozycje, ustaw rabat na
   robociznę i VAT, potem **PDF**. Na telefonie otworzy się udostępnianie,
   na komputerze plik zapisze się w `Dokumenty/Obwod`.

Zapisana wycena zachowuje swoje ceny, nawet gdy zmienisz cennik.

## Kopia zapasowa
**Ustawienia → Zrób kopię zapasową bazy.** Na telefonie wyślij ją poza telefon.

Przywrócenie na Linuksie: zamknij program i skopiuj kopię jako
`~/.local/share/pl.obwod.obwod/obwod.db`. Usuń też pliki `obwod.db-journal`,
`obwod.db-wal` i `obwod.db-shm`, jeśli są.
Na telefonie ta wersja nie ma jeszcze przywracania.

## Klucz podpisu Androida
Klucz tworzy się raz, na komputerze (potrzebne narzędzie `keytool` z Javy):

```
keytool -genkeypair -keystore obwod.p12 -storetype PKCS12 -alias obwod -keyalg RSA -keysize 4096 -validity 10000
base64 -w0 obwod.p12
```

Na GitHubie: **Settings → Secrets and variables → Actions → New repository secret**:
- `ANDROID_KEYSTORE_B64`: wynik drugiego polecenia
- `ANDROID_KEYSTORE_PASSWORD`: hasło podane przy tworzeniu

Plik `obwod.p12` i hasło przechowuj w bezpiecznym miejscu i **nie dodawaj do
repozytorium**. Pierwsze wydanie z kluczem to następna wersja. Jeśli masz już
wersję testową na telefonie, odinstaluj ją przed instalacją.

## Nowe wydanie
GitHub buduje program po każdym wysłaniu zmian do `main`. Wydanie w Releases
powstaje, gdy wersja w `pubspec.yaml` jest nowa. Przebieg widać w zakładce **Actions**.

## Kod
`lib/core` to baza i wspólne elementy, `lib/modules/*` to moduły. Testy: `flutter test`.
Czcionka DejaVu: licencja w `assets/fonts/LICENSE-DejaVu.txt`.
