# Obwód

<img src="assets/icon/obwod.png" alt="Ikona Obwód" width="128">

Program dla elektryka na Androida i Linuksa. Plan prac: [ROADMAP.md](ROADMAP.md). Serwer danych: [docs/SERWER.md](docs/SERWER.md).

## Co działa w 0.1
- klienci
- cennik usług i materiałów, import przez wklejenie, zmiana cen o procent
- wycena: robocizna i materiały osobno, rabat tylko na robociznę, VAT 8% lub 23%
- PDF wyceny z danymi firmy
- ręczna kopia zapasowa bazy (Ustawienia)

**Nie ma jeszcze synchronizacji:** telefon i komputer mają osobne dane.

## Skąd wziąć program
Po wysłaniu zmian GitHub buduje go sam: zakładka **Actions** → ostatni przebieg → **Artifacts**.

Na Linuksie: rozpakuj pobrany plik, potem `tar xzf obwod-linux.tar.gz && sh bundle/install.sh`.

## Klucz podpisu Androida (ustaw przed wpisaniem prawdziwych danych)
Bez stałego klucza każda nowa wersja APK wymaga odinstalowania poprzedniej,
co **usuwa dane z telefonu**. Klucz tworzy się raz:

```
keytool -genkeypair -keystore obwod.p12 -storetype PKCS12 -alias obwod -keyalg RSA -keysize 4096 -validity 10000
base64 -w0 obwod.p12
```

W repozytorium: Settings → Secrets and variables → Actions:
- `ANDROID_KEYSTORE_B64`: wynik drugiego polecenia
- `ANDROID_KEYSTORE_PASSWORD`: hasło podane przy tworzeniu

Plik `obwod.p12` i hasło przechowuj w bezpiecznym miejscu. Nie dodawaj ich do repozytorium.

## Dane
- Linux: `~/.local/share/pl.obwod.obwod/obwod.db`
- Android: prywatny katalog aplikacji (kopia przez Ustawienia)

## Import cennika
Cennik → ikona schowka. Jeden wiersz to `nazwa;jednostka;cena`, np. `Punkt gniazdowy;szt.;100,00`.
Można też wkleić komórki skopiowane z tabeli (rozdzielone tabulatorem).

## Układ kodu
`lib/core` to baza i wspólne elementy, `lib/modules/*` to moduły (klienci, cennik, wyceny, ustawienia).
W 0.1 moduły są katalogami jednego projektu; nowy moduł dodaje się w `lib/main.dart`.

Czcionka DejaVu: licencja w `assets/fonts/LICENSE-DejaVu.txt`.
