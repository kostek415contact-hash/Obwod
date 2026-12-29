# Serwer: 3 kroki

![Trzy kroki](img/kroki.png)

## Najprościej: jeden skrypt

Na **hoście** Proxmox (kliknij serwer po lewej, potem **Shell**) wklej:

```
bash -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/proxmox-obwod.sh)"
```

Skrypt zakłada kontener z Debianem (1 rdzeń, 512 MB, 8 GB, adres z DHCP),
instaluje serwer (zapyta o e-mail i hasło administratora panelu), włącza kopie i
aktualizacje, a na końcu wypisuje adres i kod dla programu. Potem ustaw w routerze
stały adres dla kontenera i przejdź do kroku 3. W programie: **Synchronizacja →
Nowy serwer → Szukaj w sieci domowej**.

Kroki 1 i 2 poniżej to to samo ręcznie.

## Zarządzanie kontenerem z programu

Start, restart, migawki i przydział pamięci: **Synchronizacja → Serwer i
Proxmox**. Dla kontenera, który już masz, wpisz tam jego numer, skopiuj
polecenie, wklej je na hoście Proxmox, a wypisany kod wklej w programie.

Kod daje prawa tylko do tego jednego kontenera (rola `ObwodKontener`, użytkownik
`obwod@pve`). Trzymaj go jak hasło; program zapisuje go w magazynie haseł
systemu. Ponowne uruchomienie polecenia unieważnia poprzedni kod dla tego
kontenera. Żeby odebrać dostęp: `pveum user token remove obwod@pve obwodNUMER`.
Panelu Proxmoxa (port 8006) nie przekierowuj na routerze — poza domem przez VPN.

Migawka to nie kopia zapasowa, a jej cofnięcie usuwa z serwera wszystko, co
przyszło później (urządzenia dosyłają tylko to, co same zrobiły).

## Aktualizacje i kopie z programu

Zakładka **Wersje i kopie** (tylko właściciel). Po aktualizacji do 0.75.0 pobierz
nowe pliki i zainstaluj skrypt kopii jeszcze raz, w kontenerze:

```sh
obwod-update teraz
curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/serwer-kopie.sh | sh
```

Program zapisuje tylko prośbę. Skrypt na serwerze sprawdza ją co minutę i zna
kilka czynności: kopia, próba przywrócenia, restart, aktualizacja serwera
(pliki Obwodu, nowsze PocketBase, poprawki systemu) czyszczenie danych i przywrócenie kopii z listy. Przy przywracaniu
obecne dane są odkładane obok, nie kasowane. Cel drugiej kopii nadal ustawiasz
poleceniem `obwod-kopia druga` w kontenerze.

## Krok 1. Zainstaluj PocketBase

W Proxmoxie kliknij swój serwer po lewej, potem **Shell**:

![Gdzie kliknąć w Proxmoxie](img/proxmox.png)

Wklej i naciśnij Enter:

```
bash -c "$(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/ct/pocketbase.sh)"
```

Na pytania wybierz ustawienia domyślne (**Default**). Zapisz numer kontenera
(pokaże go polecenie `pct list`).

Żeby adres serwera się nie zmieniał: w MikroTiku **IP → DHCP Server → Leases**,
prawy przycisk na kontenerze → **Make Static**.

## Krok 2. Włącz aktualizacje serwera

W tym samym oknie, zamiast `100` wpisz numer kontenera:

```
pct enter 100
```

Potem wklej:

```
sh -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/serwer-auto.sh)"
```

Skrypt od razu pobierze uprawnienia i kolekcje Obwodu, a potem co 10 minut sprawdzi ostatnie
wydanie. Jeśli serwer po zmianie nie wstanie, cofnie ją i nie będzie ponawiać tego samego wydania.
Sprawdzenie od ręki: `obwod-update`. Nie aktualizuje samego PocketBase ani systemu.

Uwaga: kto przejmie Twoje konto GitHub, może w ten sposób uruchomić swój kod na serwerze.
Włącz logowanie dwuskładnikowe. Wyłączenie: `systemctl disable --now obwod-update.timer`.

Konto możesz też założyć już przy tworzeniu serwera, w konsoli kontenera:
`sh -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/konto.sh)"`

## Dane testowe na tym samym serwerze (opcjonalnie)

Raz, wewnątrz tego samego kontenera:

```
sh -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/serwer-testowy.sh)"
```

Powstanie drugi, pusty katalog danych (`pb_data_test`) na porcie **8091**. Serwer i program
PocketBase są te same, a dane i konta osobne, więc próby nie ruszają głównych danych. W programie
włącz bazę testową (**Konto lub Baza → Zarządzaj bazami**), wpisz adres z portem 8091 i utwórz pierwsze konto (skrypt też o nie zapyta, możesz pominąć Enterem).

Usunięcie danych testowych:
`systemctl disable --now pocketbase-test && rm -rf /opt/pocketbase/pb_data_test`.

## Krok 3. Załóż konto w programie

**Konto** (na telefonie na ekranie Dziś, na komputerze na dole menu), wpisz adres kontenera z portem (przy instalacji
jak wyżej `:8080`), naciśnij **Utwórz pierwsze konto właściciela**, podaj e-mail i hasło
(minimum 8 znaków). To działa tylko, dopóki na serwerze nie ma żadnego konta. Konta pracowników
dodasz potem w **Konto → Synchronizacja i wylogowanie → Pracownicy i uprawnienia**. Na kolejnych
urządzeniach po prostu się zaloguj.

![Ekran logowania w programie](img/logowanie.png)

Zacznij od urządzenia, na którym masz już dane.

---

Poza domem: włącz tunel **Back To Home** i nic więcej nie zmieniaj.
Nie przekierowuj portu na routerze.

Kopie zapasowe, ograniczenia dla pracownika i inny sposób instalacji:
[SERWER-szczegoly.md](SERWER-szczegoly.md).
