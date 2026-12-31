# Plan prac

**1.0.0 wydane.** Teraz testy według [docs/TESTY.md](docs/TESTY.md) i poprawki
1.0.x. Otwarte pozycje poniżej są na później.

## 0.1: pierwsza wersja
- [x] szkielet aplikacji i lokalna baza
- [x] klienci i zlecenia
- [x] cennik usług i materiałów, zmiana cen
- [x] wycena: robocizna i materiały osobno, rabat tylko na robociznę, VAT
- [x] PDF wyceny (zapisana wycena zachowuje swoje ceny)

## 0.1.3: wygoda
- [x] tryb ciemny
- [x] aktualizacje z GitHuba
- [x] wersja na Windowsa

## 0.2: synchronizacja
- [x] instrukcja serwera PocketBase na Proxmox i kopii zapasowych
- [x] logowanie i role wymuszane na serwerze
- [x] pracownicy i uprawnienia zarządzane w programie
- [x] baza główna i testowa na jednym serwerze
- [x] synchronizacja telefonu i PC, odkładanie zmian przy konflikcie
- [x] automatyczna synchronizacja z zabezpieczeniami
- [x] przywracanie kopii bazy
- [x] pracownik widzi tylko przydzielone zlecenia
- [x] wycena pracownika jako szkic do zatwierdzenia, bez rabatu

## 0.3: w terenie
- [x] skanowanie kodów kreskowych
- [ ] własne naklejki QR
- [x] zdjęcia instalacji przed tynkowaniem (z podziałem na pomieszczenia)
- [x] rozdzielnice: obwody, zdjęcia, wczytywanie do protokołu
- [x] naklejka na drzwiczki (tabelka i kod QR)
- [x] podpis klienta pod protokołem
- [x] podpis klienta pod wyceną

## 0.4: firma
- [x] telefon i nawigacja do klienta
- [x] kalendarz zleceń
- [x] płatności i zaliczki
- [x] zysk na zleceniu
- [x] skanowanie faktur i paragonów (kosztów): przyjęcie na magazyn i ceny zakupu
- [x] przypomnienia o przeglądach
- [x] dane do faktury i pro forma (bez wysyłki do KSeF)

## 0.5: magazyn
- [x] lista zakupów: ogólna i dla klienta
- [x] stany, rezerwacje, przyjęcia i wydania zapisywane jako historia
- [x] minimalne stany i ostrzeżenia o brakach

## 0.6: kalkulatory i pomiary
- [ ] spadek napięcia, dobór przekroju i zabezpieczeń (z testami)
- [x] protokoły pomiarów (wpisywane ręcznie, ocena według jawnych reguł)
- [x] import danych z Sonel MPI-520 (.val6)
- [x] import protokołów z Sonel PE (.pe6)
- [x] odświeżenie interfejsu: nowocześniejszy, prostszy, z wygodami w obsłudze
- [x] czytelniejszy edytor protokołów (po pozostałych punktach)

## Później
- [x] skanowanie rozdzielnicy aparatem (rozpoznawanie tekstu na telefonie)
- [x] otwieranie protokołu z kodu QR

## Po 1.0: nowe pomysły

- [ ] pomoc AI na komputerze przy wypełnianiu protokołu (do ustalenia: model
      lokalny i zakres pomocy; wyniki pomiarów tylko z miernika lub od
      mierzącego, AI ich nie wymyśla ani nie ocenia za człowieka)
- [ ] nowy moduł: sieci komputerowe (do ustalenia: co ma obejmować)
- [ ] skanowanie rozdzielnicy: także bezpieczniki topikowe, nożowe NH (NH00
      i inne wielkości), D01/D02, charakterystyki gG i aM, „BM” i podobne
      oraz automaty (wyłączniki) w tych rozmiarach, nie tylko wkładki
      (teraz aparat rozpoznaje głównie wyłączniki B, C, D, różnicówki,
      ograniczniki i rozłączniki)
      - rozłączniki bezpiecznikowe NH (np. Apator RBK 00, 160 A, 690 V):
        prąd aparatu to nie prąd wkładki, wkładkę trzeba dopisać
      - wyłączniki kompaktowe (np. EPL, Schrack, Eaton): wpisywać nastawy
        z pokręteł, nie sam prąd obudowy
      - rozłączniki izolacyjne (np. Eaton Dumeco 160 A): nie są
        zabezpieczeniem, bez charakterystyki i oceny pętli zwarcia
- [ ] skanowanie rozdzielnicy: przekaźniki (bistabilne, czasowe,
      zmierzchowe, nadzorcze), styczniki i wyłączniki silnikowe
      - stycznik i przekaźnik: napięcie cewki i prąd styków, bez oceny pętli
        zwarcia, bo nie są zabezpieczeniem
      - wyłącznik silnikowy: zakres i nastawa prądu z pokrętła
