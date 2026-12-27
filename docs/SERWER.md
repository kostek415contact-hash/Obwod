# Serwer danych: PocketBase na Proxmox

**Uwaga:** wersja 0.1 programu jeszcze nie łączy się z serwerem. Synchronizacja i kolekcje
danych dojdą w 0.2. Teraz można przygotować i sprawdzić serwer.

Instrukcja nie została sprawdzona na prawdziwym Proxmoxie. Jeśli któryś krok zgłosi błąd, zapisz komunikat.

W przykładach: Proxmox `192.168.1.100`, kontener `192.168.1.50`, router `192.168.1.1`.
Sprawdź swoją bramę i wybierz **wolny** adres spoza puli DHCP.

## 1. Kontener (w powłoce Proxmoxa)

```
pveam update
pveam available --section system | grep debian-13
pveam download local NAZWA_Z_LISTY
pvesh get /cluster/nextid
```

Podstaw nazwę szablonu i wolny numer (tu 120):

```
pct create 120 local:vztmpl/NAZWA_Z_LISTY --hostname obwod --unprivileged 1 \
  --cores 1 --memory 512 --swap 512 --rootfs local-lvm:8 \
  --net0 name=eth0,bridge=vmbr0,ip=192.168.1.50/24,gw=192.168.1.1 \
  --features nesting=1 --onboot 1
pct start 120
```

Jeśli nie masz magazynu `local-lvm`, sprawdź nazwy poleceniem `pvesm status`.

## 2. PocketBase

Na komputerze, w katalogu projektu:

```
scp tools/pocketbase-setup.sh root@192.168.1.100:/root/
```

W powłoce Proxmoxa:

```
pct push 120 /root/pocketbase-setup.sh /root/setup.sh
pct enter 120
sh /root/setup.sh
```

Skrypt pobiera PocketBase 0.43.3, sprawdza sumę kontrolną, tworzy usługę i konto
administratora. Na końcu pokazuje adres panelu: `http://192.168.1.50:8090/_/`.

## 3. Dostęp spoza domu (Back To Home)

**Nie przekierowuj portu 8090 na routerze.** Ruch ma iść tylko przez VPN.

Test: wyłącz Wi-Fi w telefonie, włącz tunel i otwórz `http://192.168.1.50:8090/_/`.
Udział dla telefonu musi mieć włączony dostęp do sieci lokalnej (`allow-lan`).

Komputer poza domem łączy się zwykłym klientem WireGuard z osobnym udziałem
(w terminalu RouterOS):

```
/ip/cloud/back-to-home-user/add name=laptop allow-lan=yes
/ip/cloud/back-to-home-user/show-client-config [find name=laptop]
```

W starszym RouterOS menu nazywa się `back-to-home-users`.

### Ograniczenie pracownika tylko do serwera
Dostęp `allow-lan=yes` otwiera całą sieć domową. Dla cudzego telefonu dodaj na
routerze regułę i przesuń ją na początek łańcucha `forward`. `ADRES_PEERA` to adres
tunelu tej osoby z jej konfiguracji:

```
/ip/firewall/filter/add chain=forward src-address=ADRES_PEERA dst-address=!192.168.1.50 action=drop
```

To nie obejmuje samego routera (łańcuch `input`) ani IPv6. Po dodaniu sprawdź z tego
telefonu, że inne urządzenia w domu są niedostępne.

## 4. Kopie zapasowe
1. Proxmox: Datacenter → Backup → Add, codziennie, tryb Snapshot, na **inny dysk** niż kontener.
2. Panel PocketBase: Settings → Backups, włącz kopie automatyczne.
3. Raz w tygodniu szyfrowana kopia poza dom.
4. Co jakiś czas **przywróć kopię do nowego kontenera** i sprawdź, czy działa.
   Przed uruchomieniem zmień mu adres IP albo odłącz sieć.

## 5. Aktualizacje
PocketBase przed wersją 1.0 może zmieniać się niezgodnie wstecz. Przeczytaj listę zmian,
zrób migawkę (`pct snapshot 120 przed_aktualizacja`) i dopiero wtedy aktualizuj.
Wydania: https://ganigeorgiev.com/pocketbase/pocketbase/releases

Aktualizacje systemu w kontenerze: `apt update && apt upgrade`.
