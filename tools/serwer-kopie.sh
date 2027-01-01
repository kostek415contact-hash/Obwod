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

BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
APT_CONF=${APT_CONF:-/etc/apt/apt.conf.d/20auto-upgrades}
PB_BASE=${PB_BASE:-https://ganigeorgiev.com/meta/pocketbase/pocketbase/download}
HISTORY=$DEST/historia.txt

# ustawienia tylko czytamy, pliku nigdy nie wykonujemy
conf() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tail -n 1; }
set_conf() { # set_conf KLUCZ wartość
  { grep -v "^$1=" "$CONF" 2>/dev/null || true; echo "$1=$2"; } > "$CONF.nowy"
  mv "$CONF.nowy" "$CONF"
}
number() { case "$1" in '' | *[!0-9]*) return 1 ;; esac; [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
DRUGA=$(conf DRUGA)
keep() { v=$(conf "$1"); if number "$v" 1 60; then echo "$v"; else echo "$2"; fi; }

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
  prune "$base/dzienne" "$(keep DZIENNE 7)"
  prune "$base/tygodniowe" "$(keep TYGODNIOWE 4)"
  prune "$base/miesieczne" "$(keep MIESIECZNE 3)"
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

# --- stan i prośby z programu (tylko właściciel może je zapisać) ---
live_db() { db=$(data_of glowna)/data.db; [ -f "$db-wal" ]; }
sql() { sqlite3 "$db" ".timeout 10000" "$1"; }
quote() { printf '%s' "$1" | sed "s/'/''/g"; }
pb_version() { "$DIR/pocketbase" --version 2>/dev/null | awk '{print $NF}' | tr -cd '0-9.'; }
history_add() { mkdir -p "$DEST"; { cat "$HISTORY" 2>/dev/null || true; echo "$(now) · $1"; } | tail -n 20 > "$HISTORY.nowy"; mv "$HISTORY.nowy" "$HISTORY"; }

status() {
  live_db || return 0
  line() { sed -n "s/^$1: //p" "$STATE" 2>/dev/null | tail -n 1; }
  size=$(($(du -sk "$(dirname "$db")" | cut -f1) * 1024))
  files=0
  if [ -d "$(dirname "$db")/storage" ]; then
    files=$(($(du -sk "$(dirname "$db")/storage" | cut -f1) * 1024))
  fi
  sql "UPDATE server_status SET
    data_bytes=$((size - files)), files_bytes=$files, version='$(pb_version)',
    backup='$(quote "$(line 'Ostatnia kopia')")', second='$(quote "$(line 'Druga kopia')")',
    restore='$(quote "$(line 'Próba przywrócenia')")', updated='$(now)';" 2>/dev/null || return 0
  # starsza tabela nie ma tych pól: wtedy tylko podstawy
  since=$(systemctl show pocketbase -p ActiveEnterTimestamp --value 2>/dev/null || true)
  since=$([ -n "$since" ] && date -d "$since" +%s 2>/dev/null || echo 0)
  system=$(apt-get -s upgrade 2>/dev/null | grep -c '^Inst ' || true)
  log=$(journalctl -u pocketbase -p warning -n 30 --no-pager -o short-iso 2>/dev/null | cut -c1-200 || true)
  list=$(cd "$DEST" 2>/dev/null && ls -1 */*/obwod-*.tar.gz 2>/dev/null | sort -t/ -k3 -r || true)
  auto=0
  grep -q 'Unattended-Upgrade "1"' "$APT_CONF" 2>/dev/null && auto=1
  sql "UPDATE server_status SET running_since=$since, system_updates=${system:-0},
    log='$(quote "$log")', backups='$(quote "$list")', history='$(quote "$(cat "$HISTORY" 2>/dev/null || true)")',
    hour=$(keep_hour), keep_daily=$(keep DZIENNE 7), keep_weekly=$(keep TYGODNIOWE 4),
    keep_monthly=$(keep MIESIECZNE 3), night='$auto';" 2>/dev/null || true
  # kolejne pola z nowszej tabeli, osobno: brak jednego nie zabiera reszty
  disk=$(df -Pk "$(dirname "$db")" | awk 'NR == 2 { printf "disk_used=%.0f, disk_total=%.0f", $3 * 1024, $2 * 1024 }')
  newest=$(ls -1 "$DEST"/glowna/dzienne/obwod-*.tar.gz 2>/dev/null | sort | tail -n 1 || true)
  last=0
  [ -z "$newest" ] || last=$(($(wc -c < "$newest")))
  sql "UPDATE server_status SET $disk, backup_size=$last;" 2>/dev/null || return 0
  [ -f "$UNITS/obwod-update.timer" ] || return 0
  state=$(files_timer)
  # nie nadpisujemy zmiany z programu, której jeszcze nie wykonaliśmy
  sql "UPDATE server_status SET auto_files='$state' WHERE auto_files IN ('', '$(conf PLIKI)', '$state');" 2>/dev/null || return 0
  [ "$(sql 'SELECT auto_files FROM server_status;' 2>/dev/null)" != "$state" ] || set_conf PLIKI "$state"
}
files_timer() { if systemctl is-enabled -q obwod-update.timer 2>/dev/null; then echo 1; else echo 0; fi; }

# wyłącznik „pliki Obwodu same” z programu
apply_files() {
  [ -f "$UNITS/obwod-update.timer" ] || return 0
  want=$(sql 'SELECT auto_files FROM server_status;' 2>/dev/null) || return 0
  case "$want" in 0 | 1) ;; *) return 0 ;; esac
  [ "$want" != "$(conf PLIKI)" ] || return 0
  if [ "$want" != "$(files_timer)" ]; then
    if [ "$want" = 1 ]; then
      systemctl enable --now obwod-update.timer || return 0
    else
      systemctl disable --now obwod-update.timer || return 0
    fi
    history_add "pliki Obwodu same: $([ "$want" = 1 ] && echo włączone || echo wyłączone)"
  fi
  set_conf PLIKI "$want"
}
keep_hour() { v=$(conf GODZINA); if number "$v" 0 23; then echo "$v"; else echo 2; fi; }

# godzina kopii, liczba trzymanych i poprawki w nocy
apply_settings() {
  row=$(sql "SELECT hour||' '||keep_daily||' '||keep_weekly||' '||keep_monthly FROM server_status;" 2>/dev/null) || return 0
  read -r h d w m <<EOF2
$row
EOF2
  if number "${d:-}" 1 60 && number "${w:-}" 1 60 && number "${m:-}" 1 60 && number "${h:-}" 0 23; then
    set_conf DZIENNE "$d"; set_conf TYGODNIOWE "$w"; set_conf MIESIECZNE "$m"
    if [ "$h" != "$(keep_hour)" ]; then
      set_conf GODZINA "$h"
      mkdir -p "$UNITS/obwod-kopia.timer.d"
      printf '[Timer]\nOnCalendar=\nOnCalendar=*-*-* %02d:30\n' "$h" > "$UNITS/obwod-kopia.timer.d/godzina.conf"
      [ -n "${SKIP_SERVICE:-}" ] || { systemctl daemon-reload; systemctl restart obwod-kopia.timer; }
      history_add "kopie o $h:30"
    fi
  fi
  night=$(sql "SELECT night FROM server_status;" 2>/dev/null) || return 0
  auto=0
  grep -q 'Unattended-Upgrade "1"' "$APT_CONF" 2>/dev/null && auto=1
  case "$night" in 0 | 1) ;; *) return 0 ;; esac
  [ "$night" != "$auto" ] || return 0
  if [ "$night" = 1 ] && [ -z "${SKIP_SERVICE:-}" ]; then
    apt-get install -y unattended-upgrades >/dev/null 2>&1 || return 0
  fi
  printf 'APT::Periodic::Update-Package-Lists "%s";\nAPT::Periodic::Unattended-Upgrade "%s";\n' "$night" "$night" > "$APT_CONF"
  history_add "poprawki systemu w nocy: $([ "$night" = 1 ] && echo włączone || echo wyłączone)"
}

service() { [ -n "${SKIP_SERVICE:-}" ] || systemctl "$@"; }
healthy() {
  [ -z "${SKIP_SERVICE:-}" ] || return 0
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    for u in ${PB_URL:-http://127.0.0.1:8090 http://127.0.0.1:8080}; do
      curl -fsS "$u/api/health" >/dev/null 2>&1 && return 0
    done
    sleep 1
  done
  return 1
}

# tylko nowsza wersja, z oficjalnego źródła i po sprawdzeniu sumy
update_pocketbase() {
  new=$1
  old=$(pb_version)
  [ "$new" != "$old" ] && [ "$(printf '%s\n%s\n' "$old" "$new" | sort -V | tail -n 1)" = "$new" ] ||
    fail "wersja $new nie jest nowsza niż $old"
  case "$(uname -m)" in x86_64) arch=amd64 ;; aarch64) arch=arm64 ;; *) fail "nieznany procesor" ;; esac
  command -v unzip >/dev/null || apt-get install -y unzip
  t=$(mktemp -d)
  zip=pocketbase_${new}_linux_$arch.zip
  curl -fsSL -o "$t/$zip" "$PB_BASE/v$new/$zip"
  curl -fsSL -o "$t/checksums.txt" "$PB_BASE/v$new/checksums.txt"
  (cd "$t" && grep " $zip\$" checksums.txt | sha256sum -c - >/dev/null) || fail "zła suma kontrolna"
  unzip -q "$t/$zip" pocketbase -d "$t"
  backup_one glowna
  backup_one testowa
  data=$(data_of glowna)
  service stop pocketbase
  cp -p "$DIR/pocketbase" "$DIR/pocketbase.poprzedni"
  mkdir -p "$t/db"
  cp -p "$data"/data.db* "$t/db/"
  install -m 755 "$t/pocketbase" "$DIR/pocketbase"
  service start pocketbase
  if ! healthy; then
    service stop pocketbase
    cp -p "$DIR/pocketbase.poprzedni" "$DIR/pocketbase"
    rm -f "$data"/data.db*
    cp -p "$t/db"/data.db* "$data/"
    service start pocketbase
    rm -rf "$t"
    fail "serwer nie wstał na $new, wróciłem do $old"
  fi
  service try-restart pocketbase-test || true
  rm -rf "$t"
}

update_system() {
  backup_one glowna
  backup_one testowa
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -o Dpkg::Options::=--force-confold
}

# wszystko naraz: kopia, pliki Obwodu, nowsze PocketBase (gdy podane), system
update_all() {
  backup_one glowna
  backup_one testowa
  [ ! -x "$BIN/obwod-update" ] || "$BIN/obwod-update" teraz
  [ -z "$1" ] || [ "$1" = "$(pb_version)" ] || update_pocketbase "$1"
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -o Dpkg::Options::=--force-confold
}

# czyszczenie danych; konta, grupy, urządzenia i ustawienia zostają
wipe_one() { # wipe_one glowna|testowa
  data=$(data_of "$1")
  [ -f "$data/data.db" ] || return 0
  backup_one "$1"
  # osobna kopia, której nie zastąpi dzisiejsza pusta i nie skasuje przycinanie
  mkdir -p "$DEST/$1/przed-wyczyszczeniem"
  cp "$DEST/$1/dzienne/obwod-$(date +%F).tar.gz" \
    "$DEST/$1/przed-wyczyszczeniem/obwod-$(date +%F-%H%M%S).tar.gz"
  name=pocketbase; [ "$1" = testowa ] && name=pocketbase-test
  photos=$(sqlite3 "$data/data.db" "SELECT id FROM _collections WHERE name='photos';")
  service stop "$name"
  # wszystko w jednej transakcji: błąd nie zostawia połowy
  if ! sqlite3 -bail "$data/data.db" ".timeout 20000" "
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
    service start "$name"
    fail "nie udało się wyczyścić bazy $1"
  fi
  case "$photos" in '' | *[!A-Za-z0-9_]*) ;; *) rm -rf "$data/storage/$photos" ;; esac
  service start "$name"
}
wipe() {
  wipe_one glowna
  [ "$1" != wszystko ] || wipe_one testowa
}

# kopia z listy programu: nazwa musi wyglądać dokładnie jak nasze pliki
restore_named() {
  printf '%s' "$1" | grep -qE '^(glowna|testowa)/(dzienne|tygodniowe|miesieczne|przed-wyczyszczeniem)/obwod-[0-9]{4}-[0-9]{2}-[0-9]{2}(-[0-9]{6})?\.tar\.gz$' &&
    [ -f "$DEST/$1" ] || fail "nie ma takiej kopii"
  TAK=1 restore "$DEST/$1"
}

do_action() { # do_action CZYNNOŚĆ argument
  case "$1" in
    kopia) run ;;
    sprawdz) restore_test ;;
    restart) service restart pocketbase; healthy ;;
    pliki) "$BIN/obwod-update" teraz ;;
    pocketbase) update_pocketbase "$2" ;;
    system) update_system ;;
    aktualizuj) update_all "$2" ;;
    wyczysc) wipe "$2" ;;
    wyczysc-test) wipe_one testowa ;;
    przywroc) restore_named "$2" ;;
    stan) apt-get update >/dev/null 2>&1 || true ;;
    *) fail "nieznana czynność" ;;
  esac
}

clear_action() { sql "UPDATE server_status SET requested=0, action='', action_arg='';" 2>/dev/null || true; }

asked() {
  live_db || return 0
  apply_settings
  apply_files
  requested=$(sql 'SELECT requested FROM server_status;' 2>/dev/null) || return 0
  action=$(sql 'SELECT action FROM server_status;' 2>/dev/null || true)
  arg=$(sql 'SELECT action_arg FROM server_status;' 2>/dev/null || true)
  [ "$requested" != 1 ] || [ -n "$action" ] || action=kopia
  [ -n "$action" ] || return 0
  # znacznik znika przed wykonaniem: nieudana czynność nie powtarza się co minutę
  clear_action
  case "$action" in kopia | sprawdz | restart | pliki | pocketbase | system | przywroc | stan | aktualizuj | wyczysc | wyczysc-test) ;; *) return 0 ;; esac
  # w argumencie nie ma prawa być spacji ani nowej linii
  case "$arg" in *[!A-Za-z0-9./_-]*) arg="" ;; esac
  set +e
  ( set -e; do_action "$action" "$arg" )
  code=$?
  set -e
  words=$action
  case "$action" in
    kopia) words="kopia na prośbę" ;; sprawdz) words="próba przywrócenia" ;; restart) words="restart serwera" ;;
    pliki) words="pliki serwera" ;; pocketbase) words="PocketBase $arg" ;; system) words="poprawki systemu" ;;
    przywroc) words="przywrócenie $arg" ;; stan) words="" ;;
    aktualizuj) words="aktualizacja serwera" ;;
    wyczysc) words="czyszczenie danych" ;;
    wyczysc-test) words="czyszczenie danych testowych" ;;
  esac
  [ -z "$words" ] || history_add "$words: $([ "$code" = 0 ] && echo udane || echo NIEUDANE)"
  # przywrócona baza mogła mieć w sobie starą prośbę
  for _ in 1 2 3 4 5; do live_db && break; sleep 1; done
  live_db && clear_action
  status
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

# dwie czynności naraz mogłyby sobie przeszkodzić
if command -v flock >/dev/null; then
  mkdir -p "$DEST"
  case "${1:-teraz}" in
    prosba) exec 9>"$DEST/.blokada"; flock -n 9 || exit 0 ;;
    teraz | test | przywroc) exec 9>"$DEST/.blokada"; flock 9 ;;
  esac
fi

case "${1:-teraz}" in
  teraz) run; history_add "kopia codzienna"; status ;;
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
    set_conf DRUGA "$target"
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
