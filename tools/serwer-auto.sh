#!/bin/sh
# Włącza aktualizację co 10 minut serwera Obwodu. Uruchom raz WEWNĄTRZ kontenera.
# Wyłączenie: systemctl disable --now obwod-update.timer
set -eu
BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
[ -e /etc/pve ] && { echo "To jest host Proxmox. Wejdź do kontenera: pct enter NUMER"; exit 1; }
[ -x "${PB_DIR:-/opt/pocketbase}/pocketbase" ] || { echo "Nie ma PocketBase."; exit 1; }
command -v curl >/dev/null || { apt-get update && apt-get install -y curl; }

cat > "$BIN/obwod-update" <<'UPDATE'
#!/bin/sh
# Pobiera uprawnienia i kolekcje z ostatniego wydania. Nie aktualizuje
# samego PocketBase ani systemu.
set -eu
DIR=${PB_DIR:-/opt/pocketbase}
DATA=${PB_DATA:-$DIR/pb_data}
BASE=${RELEASE_URL:-https://github.com/kostek415contact-hash/Obwod/releases/latest/download}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL -o "$tmp/SHA256SUMS" "$BASE/SHA256SUMS"
curl -fsSL -o "$tmp/obwod-serwer.tar.gz" "$BASE/obwod-serwer.tar.gz"
(cd "$tmp" && grep ' [ *]*obwod-serwer.tar.gz$' SHA256SUMS | sha256sum -c - >/dev/null)
mkdir "$tmp/new" "$DIR/pb_migrations" 2>/dev/null || mkdir -p "$tmp/new" "$DIR/pb_migrations"
tar -xzf "$tmp/obwod-serwer.tar.gz" -C "$tmp/new"

# tylko nowe pliki; już wykonanych nie zmieniamy
new=""
for f in "$tmp"/new/*.js; do
  name=$(basename "$f")
  [ -e "$DIR/pb_migrations/$name" ] || new="$new $name"
done
[ -n "$new" ] || { echo "Serwer jest aktualny."; exit 0; }
# nieudanej aktualizacji nie powtarzamy co 10 minut: każda próba zatrzymuje serwer
failed="$DIR/nieudana-aktualizacja"
sum=$(sha256sum "$tmp/obwod-serwer.tar.gz" | cut -d' ' -f1)
if [ -z "${1:-}" ] && [ "$(cat "$failed" 2>/dev/null)" = "$sum" ]; then
  echo "To wydanie już się nie przyjęło. Ponowna próba: obwod-update teraz"
  exit 0
fi

healthy() {
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    for u in ${PB_URL:-http://127.0.0.1:8090 http://127.0.0.1:8080}; do
      curl -fsS "$u/api/health" >/dev/null 2>&1 && return 0
    done
    sleep 1
  done
  return 1
}

# kopia samej bazy (zdjęć migracje nie ruszają)
systemctl stop pocketbase
rm -rf "$DIR/kopia-przed-aktualizacja"
mkdir "$DIR/kopia-przed-aktualizacja"
cp -p "$DATA"/data.db* "$DIR/kopia-przed-aktualizacja/"
for name in $new; do
  cp "$tmp/new/$name" "$DIR/pb_migrations/$name"
  chmod 644 "$DIR/pb_migrations/$name"
done

if systemctl start pocketbase && healthy; then
  rm -f "$failed"
  echo "Zaktualizowano:$new"
else
  echo "Serwer nie wstał, cofam zmiany." >&2
  echo "$sum" >"$failed"
  systemctl stop pocketbase
  for name in $new; do rm -f "$DIR/pb_migrations/$name"; done
  rm -f "$DATA"/data.db*
  cp -p "$DIR"/kopia-przed-aktualizacja/data.db* "$DATA"/
  systemctl start pocketbase
  exit 1
fi
UPDATE
chmod 755 "$BIN/obwod-update"

cat > "$UNITS/obwod-update.service" <<EOF
[Unit]
Description=Aktualizacja serwera Obwodu
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=$BIN/obwod-update
EOF
cat > "$UNITS/obwod-update.timer" <<'EOF'
[Unit]
Description=Częsta aktualizacja serwera Obwodu

[Timer]
OnCalendar=*:0/10
RandomizedDelaySec=1min
Persistent=true

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable obwod-update.timer
# restart, żeby działający już zegar przyjął nowy odstęp
systemctl restart obwod-update.timer
echo "Włączone. Sprawdzam teraz:"
"$BIN/obwod-update"
