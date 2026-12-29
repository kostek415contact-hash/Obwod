#!/bin/sh
# Serwer Obwodu na Proxmoxie. Uruchom jako root na HOŚCIE Proxmox:
#   nowy kontener:  bash -c "$(curl -fsSL .../tools/proxmox-obwod.sh)"
#   tylko kod dla istniejącego kontenera 105:
#                   bash -c "$(curl -fsSL .../tools/proxmox-obwod.sh)" obwod token 105
# Można zmienić: ID, STORAGE, TEMPLATES, BRIDGE, DISK (GB), MEMORY (MB), CORES.
set -eu
RAW=${RAW:-https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main}
ROLE=ObwodKontener
USER_ID=obwod@pve
PRIVS="VM.Audit VM.PowerMgmt VM.Snapshot VM.Snapshot.Rollback VM.Config.CPU VM.Config.Memory"

fail() { echo "BŁĄD: $*" >&2; exit 1; }

command -v pct >/dev/null && command -v pveum >/dev/null ||
  fail "uruchom to na hoście Proxmox, nie w kontenerze (w panelu: nazwa serwera, Shell)"
[ "$(id -u)" = 0 ] || fail "potrzebne konto root"

# pierwszy włączony magazyn, który przyjmuje dany rodzaj danych
storage_for() {
  pvesm status -content "$1" | awk 'NR > 1 && $3 == "active" { print $1; exit }'
}

# kod do wklejenia w programie: prawa tylko do tego jednego kontenera
give_token() { # give_token NUMER
  pveum user list | grep -q "$USER_ID" || pveum user add "$USER_ID" --comment "Aplikacja Obwod"
  pveum role add "$ROLE" --privs "$PRIVS" 2>/dev/null || pveum role modify "$ROLE" --privs "$PRIVS"
  # osobny token na kontener: prawa ma tylko tam, gdzie mają je i użytkownik, i on
  name=obwod$1
  pveum user token remove "$USER_ID" "$name" >/dev/null 2>&1 || true
  secret=$(pveum user token add "$USER_ID" "$name" --privsep 1 --output-format json |
    sed -n 's/.*"value"[ ]*:[ ]*"\([^"]*\)".*/\1/p')
  [ -n "$secret" ] || fail "nie udało się utworzyć tokenu"
  pveum acl modify "/vms/$1" --users "$USER_ID" --roles "$ROLE"
  pveum acl modify "/vms/$1" --tokens "$USER_ID!$name" --roles "$ROLE"
  cert=${CERT:-/etc/pve/local/pveproxy-ssl.pem}
  [ -f "$cert" ] || cert=/etc/pve/local/pve-ssl.pem
  print=$(openssl x509 -noout -fingerprint -sha256 -in "$cert" | cut -d= -f2)
  ip=$(hostname -I | awk '{print $1}')
  echo
  echo "Kod dla programu (Synchronizacja → Serwer i Proxmox → Wklej kod):"
  echo
  echo "obwod-pve|https://$ip:8006|$(hostname -s)|$1|$USER_ID!$name|$secret|$print"
  echo
  echo "Kod to hasło do tego kontenera: nie wysyłaj go nikomu. Nie da się go pokazać"
  echo "drugi raz, a ponowne uruchomienie tworzy nowy i unieważnia ten."
}

if [ "${1:-}" = token ]; then
  [ -n "${2:-}" ] || fail "podaj numer kontenera (lista: pct list)"
  case "$2" in *[!0-9]*) fail "numer kontenera to same cyfry" ;; esac
  pct status "$2" >/dev/null || fail "nie ma kontenera $2 (lista: pct list)"
  give_token "$2"
  exit 0
fi

ID=${ID:-$(pvesh get /cluster/nextid)}
STORAGE=${STORAGE:-$(storage_for rootdir)}
TEMPLATES=${TEMPLATES:-$(storage_for vztmpl)}
[ -n "$STORAGE" ] && [ -n "$TEMPLATES" ] || fail "nie znalazłem magazynu na kontener (ustaw STORAGE i TEMPLATES)"

pveam update >/dev/null
template=$(pveam available --section system | awk '{ print $2 }' |
  grep '^debian-1[23]-standard' | sort -V | tail -n 1)
[ -n "$template" ] || fail "nie ma szablonu Debiana"
pveam list "$TEMPLATES" | grep -q "$template" || pveam download "$TEMPLATES" "$template"

echo "Zakładam kontener $ID (obwod) na magazynie $STORAGE."
pct create "$ID" "$TEMPLATES:vztmpl/$template" --hostname obwod \
  --cores "${CORES:-1}" --memory "${MEMORY:-512}" --swap 256 \
  --rootfs "$STORAGE:${DISK:-8}" \
  --net0 "name=eth0,bridge=${BRIDGE:-vmbr0},ip=dhcp" \
  --unprivileged 1 --onboot 1 --features nesting=1
pct start "$ID"

n=0
until pct exec "$ID" -- getent hosts github.com >/dev/null 2>&1; do
  n=$((n + 1))
  [ "$n" -lt 30 ] || fail "kontener $ID nie ma sieci (sprawdź most i DHCP)"
  sleep 2
done
pct exec "$ID" -- sh -c 'apt-get update -qq && apt-get install -y -qq curl ca-certificates'
# serwer i codzienne kopie (zapyta o konto administratora panelu), potem aktualizacje
pct exec "$ID" -- sh -c "curl -fsSL '$RAW/tools/pocketbase-setup.sh' -o /root/setup.sh && sh /root/setup.sh"
pct exec "$ID" -- sh -c "curl -fsSL '$RAW/tools/serwer-auto.sh' | sh" ||
  echo "UWAGA: aktualizacje się nie włączyły (docs/SERWER.md, krok 2)."
give_token "$ID"
address=$(pct exec "$ID" -- hostname -I | awk '{print $1}')
echo
echo "Serwer: $address:8090. W programie: Nowy serwer → Szukaj w sieci domowej,"
echo "potem „Utwórz pierwsze konto właściciela”. Zrób to od razu."
echo "Ustaw w routerze stały adres dla kontenera."
