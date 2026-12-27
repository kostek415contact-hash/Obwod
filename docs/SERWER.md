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

## Krok 2. Załóż konto

W tym samym oknie, zamiast `100` wpisz numer kontenera:

```
pct enter 100
```

Potem wklej:

```
sh -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/konto.sh)"
```

Podaj e-mail, hasło i rolę (Enter = właściciel). Na końcu skrypt pokaże **adres serwera**.
Konta pracowników dodasz potem w programie: **Ustawienia → Synchronizacja →
Pracownicy i uprawnienia**.

## Niech serwer aktualizuje się sam

Raz, wewnątrz kontenera:

```
sh -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/serwer-auto.sh)"
```

Co 10 minut sprawdzi ostatnie wydanie, pobierze z niego nowe uprawnienia i kolekcje Obwodu, a jeśli
serwer po tym nie wstanie, cofnie zmiany i nie będzie ponawiać tego samego wydania. Sprawdzenie od ręki: `obwod-update`.
Nie aktualizuje samego PocketBase ani systemu.

Uwaga: kto przejmie Twoje konto GitHub, może w ten sposób uruchomić swój kod na
serwerze. Włącz logowanie dwuskładnikowe. Wyłączenie:
`systemctl disable --now obwod-update.timer`.

## Dane testowe na tym samym serwerze (opcjonalnie)

Raz, wewnątrz tego samego kontenera:

```
sh -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/serwer-testowy.sh)"
```

Powstanie drugi, pusty katalog danych (`pb_data_test`) na porcie **8091**. Serwer i program
PocketBase są te same, a dane i konta osobne, więc próby nie ruszają głównych danych. Skrypt
poprosi o konto testowe (może mieć ten sam e-mail i hasło). W programie włącz bazę testową
(**Ustawienia → Bazy danych**) i zaloguj się adresem z portem 8091.

Kolejne konta testowe: uruchom skrypt jeszcze raz. Usunięcie danych testowych:
`systemctl disable --now pocketbase-test && rm -rf /opt/pocketbase/pb_data_test`.

## Krok 3. Zaloguj się w programie

**Ustawienia → Synchronizacja z serwerem**, wpisz adres z kroku 2, e-mail i hasło:

![Ekran logowania w programie](img/logowanie.png)

Zacznij od urządzenia, na którym masz już dane.

---

Poza domem: włącz tunel **Back To Home** i nic więcej nie zmieniaj.
Nie przekierowuj portu na routerze.

Kopie zapasowe, ograniczenia dla pracownika i inny sposób instalacji:
[SERWER-szczegoly.md](SERWER-szczegoly.md).
