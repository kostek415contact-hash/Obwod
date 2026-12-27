# Serwer: 3 kroki

![Trzy kroki](img/kroki.png)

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
