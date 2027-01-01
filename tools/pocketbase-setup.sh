#!/bin/sh
# Uruchom jako root WEWNĄTRZ kontenera z Debianem (nie na hoście Proxmox).
set -eu
VER=${VER:-0.43.3}
BASE=https://ganigeorgiev.com/meta/pocketbase/pocketbase/download/v$VER
ZIP=pocketbase_${VER}_linux_amd64.zip

[ -e /etc/pve ] && { echo "To jest host Proxmox. Uruchom w kontenerze."; exit 1; }
[ -e /opt/pocketbase/pocketbase ] && { echo "PocketBase już jest zainstalowany."; exit 1; }

apt-get update
apt-get install -y curl unzip ca-certificates
id pocketbase >/dev/null 2>&1 || useradd --system --home /opt/pocketbase --shell /usr/sbin/nologin pocketbase

tmp=$(mktemp -d)
cd "$tmp"
curl -fLO "$BASE/$ZIP"
curl -fLO "$BASE/checksums.txt"
grep " $ZIP\$" checksums.txt | sha256sum -c -
unzip -q "$ZIP" pocketbase
install -d -o pocketbase -g pocketbase -m 750 /opt/pocketbase /opt/pocketbase/pb_data
install -m 755 pocketbase /opt/pocketbase/pocketbase
rm -rf "$tmp"

cat > /etc/systemd/system/pocketbase.service <<EOF
[Unit]
Description=PocketBase (Obwod)
After=network-online.target
Wants=network-online.target

[Service]
User=pocketbase
WorkingDirectory=/opt/pocketbase
ExecStart=/opt/pocketbase/pocketbase serve --http=0.0.0.0:8090 --dir=/opt/pocketbase/pb_data
Restart=always
RestartSec=5
LimitNOFILE=4096
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
EOF

# kolekcje i uprawnienia programu
install -d -o pocketbase -g pocketbase -m 750 /opt/pocketbase/pb_migrations
for m in 1798000000_obwod.js 1798400000_users.js 1798500000_photos.js 1798600000_protocols.js \
  1798700000_shopping.js 1798800000_editing.js 1798900000_visits.js 1799000000_boards.js \
  1799100000_payments.js 1799200000_jobs.js \
  1799300000_stock.js 1799400000_first_owner.js \
  1799500000_presets.js 1799600000_permissions.js 1799700000_approval.js 1799800000_mine.js 1799900000_security.js 1800000000_changes.js 1800100000_switch.js 1800200000_status.js 1800300000_server_actions.js 1800400000_server_extras.js 1800500000_password8.js 1800600000_wipe_test.js; do
  curl -fL -o "/opt/pocketbase/pb_migrations/$m" \
    "https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/server/pb_migrations/$m"
done

printf 'E-mail administratora: '
read -r email
printf 'Hasło (minimum 15 znaków): '
stty -echo; read -r pass; stty echo; echo
while [ "${#pass}" -lt 15 ]; do
  printf 'Za krótkie. Hasło (minimum 15 znaków): '
  stty -echo; read -r pass; stty echo; echo
done
runuser -u pocketbase -- /opt/pocketbase/pocketbase superuser upsert --dir=/opt/pocketbase/pb_data -- "$email" "$pass"
unset pass

systemctl daemon-reload
systemctl enable --now pocketbase
sleep 3
curl -fsS http://127.0.0.1:8090/api/health && echo
# codzienne kopie danych
curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/tools/serwer-kopie.sh | sh ||
  echo "UWAGA: kopie się nie włączyły. Uruchom później tools/serwer-kopie.sh (README)."
echo "Gotowe. Panel: http://$(hostname -I | awk '{print $1}'):8090/_/"
