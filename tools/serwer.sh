#!/bin/sh
# Serwer Obwodu na jednej maszynie: główny (8080) i testowy (8091).
# Główny bierze pliki z gałęzi main, testowy z gałęzi test, więc sprawdzanie
# nowości nie rusza danych ani plików głównego. Uruchom WEWNĄTRZ kontenera.
#
#   obwod-serwer            zaktualizuj oba
#   obwod-serwer test       tylko testowy
#   obwod-serwer main       tylko główny
set -eu
umask 077
DIR=${PB_DIR:-/opt/pocketbase}
TEST=${PB_TEST_DATA:-$DIR/pb_data_test}
PORT=${TEST_PORT:-8091}
DEST=${KOPIE_DIR:-/opt/obwod-kopie}
BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
SOURCE=${TOOLS_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Obwod/test}
MIGRATIONS=$DIR/test_migrations
FILES="1798000000_obwod.js 1798400000_users.js 1798500000_photos.js
1798600000_protocols.js 1798700000_shopping.js 1798800000_editing.js
1798900000_visits.js 1799000000_boards.js 1799100000_payments.js
1799200000_jobs.js 1799300000_stock.js 1799400000_first_owner.js
1799500000_presets.js 1799600000_permissions.js 1799700000_approval.js
1799800000_mine.js 1799900000_security.js 1800000000_changes.js
1800100000_switch.js 1800200000_status.js 1800300000_server_actions.js
1800400000_server_extras.js 1800500000_password8.js 1800600000_wipe_test.js"

fail() { echo "BŁĄD: $*" >&2; exit 1; }
service() { [ -n "${SKIP_SERVICE:-}" ] || systemctl "$@"; }
sql() { sqlite3 "$TEST/data.db" ".timeout 10000" "$1"; }

# --- główny: tym, co już jest w kontenerze, z wydań main ---
main_server() {
  if [ -x "$BIN/obwod-update" ]; then
    "$BIN/obwod-update" teraz
    echo "Główny (8080): aktualny względem gałęzi main."
  else
    echo "Główny: brak obwod-update, nic nie zmieniam."
  fi
}

# --- testowy: wszystko z gałęzi test ---
fetch() { # pobiera całość albo nic
  new=$(mktemp -d)
  mkdir "$new/m"
  for m in $FILES; do
    curl -fsSL -o "$new/m/$m" "$SOURCE/server/pb_migrations/$m" ||
      { rm -rf "$new"; fail "nie pobrałem $m, nic nie zmieniam"; }
  done
  if ! curl -fsSL -o "$new/serwer.sh" "$SOURCE/tools/serwer.sh" || ! sh -n "$new/serwer.sh"; then
    rm -rf "$new"
    fail "nie pobrałem serwer.sh, nic nie zmieniam"
  fi
  mkdir -p "$MIGRATIONS" "$BIN"
  cp "$new/m/"*.js "$MIGRATIONS/"
  chmod 755 "$MIGRATIONS"
  chmod 644 "$MIGRATIONS/"*.js
  # przez mv: ten plik może właśnie się wykonywać
  cp "$new/serwer.sh" "$BIN/obwod-serwer.nowy"
  chmod 755 "$BIN/obwod-serwer.nowy"
  mv "$BIN/obwod-serwer.nowy" "$BIN/obwod-serwer"
  rm -rf "$new"
}

units() {
  owner=$(stat -c %U "$TEST")
  mkdir -p "$UNITS"
  cat > "$UNITS/pocketbase-test.service" <<UNIT
[Unit]
Description=PocketBase (Obwod, dane testowe)
After=pocketbase.service
PartOf=pocketbase.service

[Service]
User=$owner
WorkingDirectory=$DIR
ExecStart=$DIR/pocketbase serve --http=0.0.0.0:$PORT --dir=$TEST --migrationsDir=$MIGRATIONS
Restart=always
RestartSec=5
NoNewPrivileges=true

[Install]
WantedBy=pocketbase.service multi-user.target
UNIT
  cat > "$UNITS/obwod-serwer.service" <<UNIT
[Unit]
Description=Obwod: prosby z bazy testowej
[Service]
Type=oneshot
ExecStart=$BIN/obwod-serwer prosba
UNIT
  cat > "$UNITS/obwod-serwer.timer" <<UNIT
[Unit]
Description=Obwod: prosby z bazy testowej
[Timer]
OnBootSec=1min
OnUnitActiveSec=1min
AccuracySec=5s
[Install]
WantedBy=timers.target
UNIT
  chmod 644 "$UNITS/pocketbase-test.service" "$UNITS/obwod-serwer.service" "$UNITS/obwod-serwer.timer"
}

# po tym program poznaje, że bazy testowej ktoś pilnuje
status() {
  set -- $(df -kP "$DIR" | awk 'NR==2 {printf "%.0f %.0f", $3*1024, $2*1024}')
  sql "UPDATE server_status SET disk_used=${1:-0}, disk_total=${2:-1}, updated='$(date '+%Y-%m-%d %H:%M')';"
}

test_server() {
  [ -x "$DIR/pocketbase" ] || fail "nie ma PocketBase. Najpierw zainstaluj serwer."
  for tool in curl sqlite3; do
    command -v "$tool" >/dev/null || { apt-get update && apt-get install -y "$tool"; }
  done
  fetch
  if [ ! -d "$TEST" ]; then
    mkdir -p "$TEST"
    chown "$(stat -c %U "$DIR/pb_data")" "$TEST"
    chmod 750 "$TEST"
  fi
  units
  service daemon-reload
  service enable pocketbase-test
  service restart pocketbase-test
  service enable --now obwod-serwer.timer
  # baza i jej zmiany powstają przy starcie, chwilę to trwa
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    status 2>/dev/null && break
    sleep 2
  done
  echo "Testowy ($PORT): pliki z gałęzi test."
}

backup() { # kopia przed czyszczeniem, w miejscu znanym listom kopii
  tmp=$(mktemp -d)
  sql ".backup '$tmp/data.db'"
  [ "$(sqlite3 "$tmp/data.db" 'PRAGMA quick_check;')" = ok ] || { rm -rf "$tmp"; fail "baza testowa jest uszkodzona"; }
  [ ! -d "$TEST/storage" ] || cp -a "$TEST/storage" "$tmp/storage"
  [ ! -d "$MIGRATIONS" ] || cp -a "$MIGRATIONS" "$tmp/pb_migrations"
  mkdir -p "$DEST/testowa/przed-wyczyszczeniem"
  tar -czf "$DEST/testowa/przed-wyczyszczeniem/obwod-$(date +%F-%H%M%S).tar.gz" -C "$tmp" .
  rm -rf "$tmp"
}

# czyszczenie danych testowych; konta, grupy i urządzenia zostają
wipe() {
  backup
  photos=$(sql "SELECT id FROM _collections WHERE name='photos';")
  owner=$(stat -c %U "$TEST")
  service stop pocketbase-test
  # wszystko w jednej transakcji: błąd nie zostawia połowy
  if ! sqlite3 -bail "$TEST/data.db" ".timeout 20000" "
    BEGIN;
    DROP TRIGGER IF EXISTS changes_no_delete;
    DELETE FROM changes;
    DELETE FROM changes_state;
    DELETE FROM records;
    DELETE FROM photos;
    DELETE FROM editing;
    CREATE TRIGGER changes_no_delete BEFORE DELETE ON changes
      BEGIN SELECT RAISE(ABORT, 'zmian nie mozna kasowac'); END;
    UPDATE users SET epoch='w-$(date +%s)-$$';
    COMMIT;"; then
    service start pocketbase-test
    fail "nie udało się wyczyścić bazy testowej"
  fi
  case "$photos" in '' | *[!A-Za-z0-9_]*) ;; *) rm -rf "$TEST/storage/$photos" ;; esac
  chown -R "$owner" "$TEST" 2>/dev/null || true
  service start pocketbase-test
}

# prośby z programu połączonego z bazą testową
asked() {
  [ -f "$TEST/data.db" ] || return 0
  [ "$(sql 'SELECT requested FROM server_status;' 2>/dev/null)" = 1 ] || return 0
  action=$(sql 'SELECT action FROM server_status;')
  # znacznik znika przed wykonaniem: nieudana czynność nie powtarza się co minutę
  sql "UPDATE server_status SET requested=0, action='', action_arg='';"
  # aktualizacje systemu i główny serwer nie należą do testów
  case "$action" in
    wyczysc-test) wipe ;;
    restart) service restart pocketbase-test ;;
  esac
  status
}

[ -e /etc/pve ] && fail "to jest host Proxmox. Wejdź do kontenera: pct enter NUMER"
case "${1:-wszystko}" in
  wszystko) main_server; test_server ;;
  test) test_server ;;
  main) main_server ;;
  prosba) asked ;;
  *) fail "użycie: obwod-serwer [test|main]" ;;
esac
