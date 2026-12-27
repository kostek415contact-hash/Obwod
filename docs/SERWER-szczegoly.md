# Serwer danych: szczegóły

Prosta instrukcja w trzech krokach: [SERWER.md](SERWER.md).

Program łączy się z serwerem od wersji 0.2.0. Po instalacji zrób jeszcze
[przygotowanie dla Obwodu](#przygotowanie-dla-obwodu-i-konta).

Instrukcja nie została sprawdzona na prawdziwym Proxmoxie. Jeśli któryś krok zgłosi błąd, zapisz komunikat.

W przykładach: Proxmox `192.168.1.100`, kontener `192.168.1.50`, router `192.168.1.1`.
Sprawdź swoją bramę i wybierz **wolny** adres spoza puli DHCP.

## Sposób A: community-scripts (najprostszy, zalecany na start)

[community-scripts.org](https://community-scripts.org/) to skrypty społeczności (nie firmy Proxmox),
które same tworzą kontener i instalują program. Skrypt działa jako root na hoście,
więc warto najpierw go przejrzeć. W powłoce Proxmoxa:

```
bash -c "$(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/ct/pocketbase.sh)"
```

Domyślnie: Debian 13, 1 rdzeń, 512 MB RAM, 8 GB dysku. W trybie zaawansowanym ustaw
stały adres IP. PocketBase nasłuchuje na porcie **8080** i działa w kontenerze jako root.

Skrypt nie tworzy konta administratora. Wejdź do kontenera (`pct enter NUMER`) i wpisz:

```
cd /opt/pocketbase
read -r -p "E-mail: " E; read -r -s -p "Hasło: " P; echo
./pocketbase superuser upsert "$E" "$P"; unset P
```

Panel: `http://ADRES_KONTENERA:8080/_/`. **Zrób to od razu po instalacji.**

## Sposób B: własny skrypt z tego repozytorium

Osobny użytkownik usługi zamiast roota i sprawdzanie sumy kontrolnej. Port **8090**.
Użyj tylko jednego ze sposobów.

### Kontener (w powłoce Proxmoxa)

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

### PocketBase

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

## Przygotowanie dla Obwodu i konta

**Sposób B** robi pierwszy krok sam. W **sposobie A** (albo gdy serwer już stoi)
wejdź do kontenera (`pct enter NUMER`) i wpisz:

```
mkdir -p /opt/pocketbase/pb_migrations
curl -fL -o /opt/pocketbase/pb_migrations/1798000000_obwod.js \
  https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/server/pb_migrations/1798000000_obwod.js
systemctl restart pocketbase
```

Potem w panelu administratora (`/_/`) otwórz kolekcję **users** → **New record** i załóż
konto dla każdej osoby: e-mail, hasło i **role**:

| role | może |
|---|---|
| `owner` | wszystko |
| `worker` | dodawać i zmieniać klientów i wyceny; bez cennika, danych firmy i usuwania |
| `viewer` | tylko oglądać |

Konto administratora z panelu nie służy do logowania w programie. Załóż sobie osobne
konto `owner`. W programie: Ustawienia → Synchronizacja z serwerem.

* Pierwsze logowanie zrób na urządzeniu, na którym masz dane. Jeśli ten sam cennik
  wpisałeś osobno na dwóch urządzeniach, pozycje się zdublują.
* Po zabraniu komuś dostępu usuń jego konto i udział VPN. Dane już pobrane zostają
  na jego urządzeniu.
* W sieci domowej połączenie jest zwykłym http. Poza domem szyfruje je VPN.

## Dostęp spoza domu (Back To Home)

**Nie przekierowuj portu PocketBase (8080 lub 8090) na routerze.** Ruch ma iść tylko przez VPN.

Test: wyłącz Wi-Fi w telefonie, włącz tunel i otwórz `http://192.168.1.50:PORT/_/` (8080 w sposobie A, 8090 w B).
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

## Kopie zapasowe
1. Proxmox: Datacenter → Backup → Add, codziennie, tryb Snapshot, na **inny dysk** niż kontener.
2. Panel PocketBase: Settings → Backups, włącz kopie automatyczne.
3. Raz w tygodniu szyfrowana kopia poza dom.
4. Co jakiś czas **przywróć kopię do nowego kontenera** i sprawdź, czy działa.
   Przed uruchomieniem zmień mu adres IP albo odłącz sieć.

## Aktualizacje
W sposobie A aktualizuje się przez ponowne uruchomienie skryptu wewnątrz kontenera (polecenie `update`).
PocketBase przed wersją 1.0 może zmieniać się niezgodnie wstecz. Przeczytaj listę zmian,
zrób migawkę (`pct snapshot 120 przed_aktualizacja`) i dopiero wtedy aktualizuj.
Wydania: https://ganigeorgiev.com/pocketbase/pocketbase/releases

Aktualizacje systemu w kontenerze: `apt update && apt upgrade`.
