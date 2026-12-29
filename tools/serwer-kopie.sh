#!/bin/sh
# Codzienne kopie serwera Obwodu. Uruchom raz WEWNĄTRZ kontenera (można powtarzać).
# Potem: obwod-kopia stan | teraz | test | lista | przywroc PLIK | druga CEL
# Wyłączenie: systemctl disable --now obwod-kopia.timer
set -eu
BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
[ -e /etc/pve ] && { echo "To jest host Proxmox. Wejdź do kontenera: pct enter NUMER"; exit 1; }
[ -x "${PB_DIR:-/opt/pocketbase}/pocketbase" ] || { echo "Nie ma PocketBase."; exit 1; }
if ! command -v sqlite3 >/dev/null || ! command -v curl >/dev/null; then
  apt-get update && apt-get install -y sqlite3 curl
fi
mkdir -p "$BIN" "$UNITS"

cat > "$BIN/obwod-kopia" <<'KOPIA'
#!/bin/sh
# Kopie danych Obwodu: 7 dziennych, 4 tygodniowe, 3 miesięczne, druga kopia
# poza serwerem i cotygodniowa próba przywrócenia.
set -eu
umask 077
DIR=${PB_DIR:-/opt/pocketbase}
DEST=${KOPIE_DIR:-/opt/obwod-kopie}
CONF=${KOPIE_CONF:-/etc/obwod-kopie.conf}
KEY=${KOPIE_KEY:-/root/.ssh/obwod-kopie}
PORT=${KOPIE_PORT:-8199}
STATE=$DEST/stan.txt

DRUGA=""
if [ -f "$CONF" ]; then DRUGA=$(sed -n 's/^DRUGA=//p' "$CONF" | tail -n 1); fi

fail() { echo "BŁĄD: $*" >&2; exit 1; }
note() { # note KLUCZ treść
  mkdir -p "$DEST"
  { grep -v "^$1: " "$STATE" 2>/dev/null || true; echo "$1: $2"; } > "$STATE.nowy"
  mv "$STATE.nowy" "$STATE"
}
now() { date '+%Y-%m-%d %H:%M'; }
data_of() { case "$1" in glowna) echo "${PB_DATA:-$DIR/pb_data}" ;; testowa) echo "${PB_TEST_DATA:-$DIR/pb_data_test}" ;; esac; }

# zostawia N najnowszych (nazwy zawierają datę)
prune() { # prune KATALOG N
  ls -1 "$1" 2>/dev/null | grep '^obwod-.*\.tar\.gz$' | sort -r | tail -n +$(($2 + 1)) |
    while read -r old; do rm -f "$1/$old"; done
}

backup_one() { # backup_one glowna|testowa
  data=$(data_of "$1")
  [ -f "$data/data.db" ] || return 0
  tmp=$(mktemp -d)
  # .backup daje spójną kopię także przy działającym serwerze
  sqlite3 "$data/data.db" ".timeout 20000" ".backup '$tmp/data.db'"
  [ "$(sqlite3 "$tmp/data.db" 'PRAGMA quick_check;')" = ok ] || { rm -rf "$tmp"; fail "baza $1 jest uszkodzona"; }
  if [ -d "$data/storage" ]; then cp -a "$data/storage" "$tmp/storage"; fi
  if [ -d "$DIR/pb_migrations" ]; then cp -a "$DIR/pb_migrations" "$tmp/pb_migrations"; fi
  base=$DEST/$1
  mkdir -p "$base/dzienne" "$base/tygodniowe" "$base/miesieczne"
  day=$(date +%F)
  file=$base/dzienne/obwod-$day.tar.gz
  tar -czf "$file.tmp" -C "$tmp" .
  mv "$file.tmp" "$file"
  rm -rf "$tmp"
  # pierwsza kopia w tygodniu i w miesiącu zostaje na dłużej
  week=$(date +%G-%V)
  if [ ! -f "$base/.tydzien" ] || [ "$(cat "$base/.tydzien")" != "$week" ]; then
    cp "$file" "$base/tygodniowe/"; echo "$week" > "$base/.tydzien"
  fi
  month=$(date +%Y-%m)
  if [ ! -f "$base/.miesiac" ] || [ "$(cat "$base/.miesiac")" != "$month" ]; then
    cp "$file" "$base/miesieczne/"; echo "$month" > "$base/.miesiac"
  fi
  prune "$base/dzienne" 7
  prune "$base/tygodniowe" 4
  prune "$base/miesieczne" 3
  echo "Kopia ($1): $file ($(du -h "$file" | cut -f1))"
}

# druga kopia: na drugim miejscu trzymamy więcej i nigdy nie kasujemy
# wszystkiego tylko dlatego, że tu czegoś brakuje
send() {
  [ -n "$DRUGA" ] || { note "Druga kopia" "nieustawiona (obwod-kopia druga CEL)"; return 0; }
  ssh_opts="-i $KEY -o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=accept-new"
  for set in glowna testowa; do
    for kind in dzienne:14 tygodniowe:8 miesieczne:6; do
      folder=${kind%:*}; keep=${kind#*:}
      newest=$(ls -1 "$DEST/$set/$folder" 2>/dev/null | grep '^obwod-.*\.tar\.gz$' | sort | tail -n 1 || true)
      [ -n "$newest" ] || continue
      case "$DRUGA" in
        *:*)
          host=${DRUGA%%:*}; path=${DRUGA#*:}
          ssh $ssh_opts "$host" "mkdir -p '$path/$set/$folder'" || return 1
          scp -q $ssh_opts "$DEST/$set/$folder/$newest" "$host:$path/$set/$folder/" || return 1
          ssh $ssh_opts "$host" "cd '$path/$set/$folder' && ls -1 | grep '^obwod-.*tar.gz\$' | sort -r | tail -n +$((keep + 1)) | xargs -r rm -f" || return 1
          ;;
        *)
          [ -d "$DRUGA" ] || return 1
          mkdir -p "$DRUGA/$set/$folder" && cp "$DEST/$set/$folder/$newest" "$DRUGA/$set/$folder/" || return 1
          prune "$DRUGA/$set/$folder" "$keep"
          ;;
      esac
    done
  done
  note "Druga kopia" "$(now) wysłana do $DRUGA"
}

# rozpakowuje kopię, sprawdza bazę i uruchamia na niej serwer na osobnym porcie
check_archive() { # check_archive PLIK
  t=$(mktemp -d)
  ok=""
  if tar -xzf "$1" -C "$t" 2>/dev/null && [ -f "$t/data.db" ] &&
    [ "$(sqlite3 "$t/data.db" 'PRAGMA integrity_check;')" = ok ]; then
    records=$(sqlite3 "$t/data.db" 'SELECT count(*) FROM changes;' 2>/dev/null ||
      sqlite3 "$t/data.db" 'SELECT count(*) FROM records;' 2>/dev/null || echo "?")
    mkdir "$t/data"
    cp "$t/data.db" "$t/data/"
    [ -d "$t/pb_migrations" ] || mkdir "$t/pb_migrations"
    "$DIR/pocketbase" serve --http="127.0.0.1:$PORT" --dir="$t/data" \
      --migrationsDir="$t/pb_migrations" > "$t/serve.log" 2>&1 &
    pid=$!
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
      kill -0 "$pid" 2>/dev/null || break
      if curl -fsS "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1; then ok=1; break; fi
      sleep 1
    done
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  rm -rf "$t"
  [ -n "$ok" ]
}

restore_test() {
  file=$(ls -1 "$DEST/glowna/dzienne"/obwod-*.tar.gz 2>/dev/null | sort | tail -n 1 || true)
  [ -n "$file" ] || fail "nie ma jeszcze żadnej kopii"
  if check_archive "$file"; then
    note "Próba przywrócenia" "$(now) udana ($(basename "$file"), wpisów: $records)"
    touch "$DEST/.test"
    echo "Próba przywrócenia udana: $records wpisów."
  else
    note "Próba przywrócenia" "$(now) NIEUDANA ($(basename "$file"))"
    echo "BŁĄD: kopia $(basename "$file") nie daje się przywrócić." >&2
    return 1
  fi
}

# stan dla właściciela w programie; tylko gdy serwer działa (są pliki -wal)
status() {
  db=$(data_of glowna)/data.db
  [ -f "$db-wal" ] || return 0
  line() { sed -n "s/^$1: //p" "$STATE" 2>/dev/null | tail -n 1 | sed "s/'/''/g"; }
  size=$(($(du -sk "$(dirname "$db")" | cut -f1) * 1024))
  files=0
  if [ -d "$(dirname "$db")/storage" ]; then
    files=$(($(du -sk "$(dirname "$db")/storage" | cut -f1) * 1024))
  fi
  version=$("$DIR/pocketbase" --version 2>/dev/null | awk '{print $NF}' | tr -cd '0-9.')
  sqlite3 "$db" ".timeout 10000" "UPDATE server_status SET
    data_bytes=$((size - files)), files_bytes=$files, version='$version',
    backup='$(line 'Ostatnia kopia')', second='$(line 'Druga kopia')',
    restore='$(line 'Próba przywrócenia')', updated='$(now)';" 2>/dev/null || true
}

# „Kopia teraz” z programu: tylko znacznik w bazie, żadnych poleceń
asked() {
  db=$(data_of glowna)/data.db
  [ -f "$db-wal" ] || return 0
  [ "$(sqlite3 "$db" ".timeout 10000" 'SELECT requested FROM server_status;' 2>/dev/null)" = 1 ] || return 0
  sqlite3 "$db" ".timeout 10000" 'UPDATE server_status SET requested=0;'
  run
}

run() {
  mkdir -p "$DEST"
  chmod 700 "$DEST"
  backup_one glowna
  backup_one testowa
  note "Ostatnia kopia" "$(now)"
  result=0
  send || { note "Druga kopia" "$(now) NIEUDANA ($DRUGA)"; echo "BŁĄD: druga kopia się nie udała ($DRUGA)." >&2; result=1; }
  # próba przywrócenia raz w tygodniu
  if [ ! -f "$DEST/.test" ] || [ -n "$(find "$DEST/.test" -mtime +6)" ]; then
    restore_test || result=1
  fi
  status
  return $result
}

# urządzenia po tym znaku poznają, że mają przyjąć stan z serwera od nowa
mark_restored() { # mark_restored PLIK_BAZY
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    sqlite3 "$1" ".timeout 10000" "UPDATE users SET epoch='$(date +%s)-$$';" 2>/dev/null && return 0
    sleep 1
  done
  echo "UWAGA: nie zapisałem znaku przywrócenia. Na urządzeniach wyloguj się, zmień serwer i zaloguj od nowa." >&2
}

restore() { # restore PLIK [glowna|testowa]
  file=$1; set=${2:-}
  [ -f "$file" ] || fail "nie ma pliku $file (lista: obwod-kopia lista)"
  if [ -z "$set" ]; then case "$file" in */testowa/*) set=testowa ;; *) set=glowna ;; esac; fi
  data=$(data_of "$set")
  check_archive "$file" || fail "ta kopia nie przeszła sprawdzenia, nic nie zmieniam"
  echo "Przywracam bazę $set z pliku $(basename "$file"). Obecne dane zostaną odłożone, nie skasowane."
  if [ "${TAK:-}" != 1 ]; then
    printf 'Wpisz TAK, żeby kontynuować: '
    read -r answer
    [ "$answer" = TAK ] || fail "przerwane"
  fi
  service=pocketbase; [ "$set" = testowa ] && service=pocketbase-test
  owner=$(stat -c %U "$data" 2>/dev/null || stat -c %U "$DIR")
  [ -n "${SKIP_SERVICE:-}" ] || systemctl stop "$service"
  aside=$data.przed-przywroceniem-$(date +%Y%m%d-%H%M%S)
  if [ -d "$data" ]; then mv "$data" "$aside"; fi
  mkdir -p "$data"
  tar -xzf "$file" -C "$data" --exclude=./pb_migrations
  chown -R "$owner" "$data" 2>/dev/null || true
  [ -n "${SKIP_SERVICE:-}" ] || systemctl start "$service"
  mark_restored "$data/data.db"
  chown -R "$owner" "$data" 2>/dev/null || true
  echo "Przywrócono. Poprzednie dane: $aside"
  echo "Wróciły też konta i hasła z dnia kopii. Urządzenia pobiorą dane przy następnej synchronizacji." 
}

case "${1:-teraz}" in
  teraz) run ;;
  prosba) asked ;;
  test) restore_test ;;
  stan)
    cat "$STATE" 2>/dev/null || echo "Nie ma jeszcze żadnej kopii."
    echo "Kopie na serwerze: $DEST ($(du -sh "$DEST" 2>/dev/null | cut -f1 || echo 0))"
    ;;
  lista) ls -1 "$DEST"/*/*/obwod-*.tar.gz 2>/dev/null || echo "Brak kopii." ;;
  przywroc) [ -n "${2:-}" ] || fail "podaj plik: obwod-kopia przywroc PLIK"; restore "$2" "${3:-}" ;;
  druga)
    target=${2:-}
    [ -n "$target" ] || fail "podaj cel: katalog (np. /mnt/kopie) albo uzytkownik@komputer:katalog"
    case "$target" in *[!A-Za-z0-9@._:/~-]*) fail "w celu nie może być spacji ani znaków specjalnych" ;; esac
    case "$target" in
      *:*)
        command -v ssh >/dev/null || apt-get install -y openssh-client
        if [ ! -f "$KEY" ]; then
          mkdir -p "$(dirname "$KEY")"
          ssh-keygen -q -t ed25519 -N '' -C obwod-kopie -f "$KEY"
        fi
        echo "Na drugim komputerze dopisz tę linię do ~/.ssh/authorized_keys:"
        cat "$KEY.pub"
        echo "Potem sprawdź: obwod-kopia teraz"
        ;;
      *)
        [ -d "$target" ] || fail "nie ma katalogu $target"
        [ "$(stat -c %d "$target")" != "$(stat -c %d "$DIR")" ] ||
          echo "UWAGA: ten katalog jest na tym samym dysku co serwer. Przy awarii dysku przepadnie razem z nim."
        ;;
    esac
    echo "DRUGA=$target" > "$CONF"
    echo "Zapisano."
    ;;
  *) fail "polecenia: stan, teraz, test, lista, przywroc PLIK, druga CEL" ;;
esac
KOPIA
chmod 755 "$BIN/obwod-kopia"

cat > "$UNITS/obwod-kopia.service" <<EOF
[Unit]
Description=Kopia danych serwera Obwodu
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=$BIN/obwod-kopia teraz
EOF
cat > "$UNITS/obwod-kopia.timer" <<'EOF'
[Unit]
Description=Codzienna kopia serwera Obwodu

[Timer]
OnCalendar=*-*-* 02:20
RandomizedDelaySec=20min
Persistent=true

[Install]
WantedBy=timers.target
EOF
cat > "$UNITS/obwod-prosba.service" <<EOF
[Unit]
Description=Kopia na prośbę z programu

[Service]
Type=oneshot
ExecStart=$BIN/obwod-kopia prosba
EOF
cat > "$UNITS/obwod-prosba.timer" <<'EOF'
[Unit]
Description=Sprawdza, czy program prosi o kopię

[Timer]
OnBootSec=2min
OnUnitActiveSec=1min
AccuracySec=10s

[Install]
WantedBy=timers.target
EOF
if [ -z "${SKIP_SERVICE:-}" ]; then
  systemctl daemon-reload
  systemctl enable obwod-prosba.timer
  systemctl restart obwod-prosba.timer
  systemctl enable obwod-kopia.timer
  systemctl restart obwod-kopia.timer
  echo "Włączone: kopia codziennie około 2:30. Robię pierwszą teraz:"
  "$BIN/obwod-kopia" teraz
  echo "Drugą kopię poza serwerem ustawisz poleceniem: obwod-kopia druga CEL (zobacz README)."
fi
