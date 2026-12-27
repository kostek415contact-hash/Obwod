#!/bin/sh
# Drugi, testowy zbiór danych na TYM SAMYM serwerze: ten sam kontener i ten sam
# program PocketBase, ale osobny katalog danych i port. Uruchom WEWNĄTRZ
# kontenera. Można uruchamiać wiele razy.
set -eu
DIR=${PB_DIR:-/opt/pocketbase}
DATA=${PB_DATA:-$DIR/pb_data}
TEST=${PB_TEST_DATA:-$DIR/pb_data_test}
PORT=${TEST_PORT:-8091}
SOURCE=${TOOLS_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools}
UNITS=${UNIT_DIR:-/etc/systemd/system}

[ -e /etc/pve ] && { echo "To jest host Proxmox. Wejdź do kontenera: pct enter NUMER"; exit 1; }
[ -x "$DIR/pocketbase" ] && [ -d "$DATA" ] || { echo "Nie ma PocketBase. Najpierw zainstaluj serwer."; exit 1; }
command -v curl >/dev/null || { apt-get update && apt-get install -y curl; }

owner=$(stat -c %U "$DATA")
mkdir -p "$TEST"
chown "$owner" "$TEST"
chmod 750 "$TEST"

# Rusza, staje i restartuje się razem z serwerem głównym, więc dostaje też
# jego aktualizacje.
cat > "$UNITS/pocketbase-test.service" <<EOF
[Unit]
Description=PocketBase (Obwod, dane testowe)
After=pocketbase.service
PartOf=pocketbase.service

[Service]
User=$owner
WorkingDirectory=$DIR
ExecStart=$DIR/pocketbase serve --http=0.0.0.0:$PORT --dir=$TEST
Restart=always
RestartSec=5
NoNewPrivileges=true

[Install]
WantedBy=pocketbase.service multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now pocketbase-test

echo "Konto właściciela możesz założyć teraz albo w programie (wtedy sam Enter)."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL -o "$tmp/konto.sh" "$SOURCE/konto.sh"
PB_DIR="$DIR" PB_DATA="$TEST" PB_URL="http://127.0.0.1:$PORT" SKIP_SERVICE=1 sh "$tmp/konto.sh"

ip=$(hostname -I 2>/dev/null | awk '{print $1}')
echo "Adres danych testowych w programie: ${ip:-ADRES_KONTENERA}:$PORT"
echo "Bez konta: w programie „Utwórz pierwsze konto właściciela”."
