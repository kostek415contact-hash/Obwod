#!/bin/sh
# Przygotowuje PocketBase dla Obwodu i zakłada konto do programu.
# Uruchom WEWNĄTRZ kontenera z PocketBase. Można uruchamiać wiele razy.
set -eu
DIR=${PB_DIR:-/opt/pocketbase}
DATA=${PB_DATA:-$DIR/pb_data}
MIGRATIONS="1798000000_obwod.js 1798400000_users.js 1798500000_photos.js 1798600000_protocols.js 1798700000_shopping.js 1798800000_editing.js 1798900000_visits.js 1799000000_boards.js 1799100000_payments.js 1799200000_jobs.js 1799300000_stock.js 1799400000_first_owner.js 1799500000_presets.js 1799600000_permissions.js 1799700000_approval.js 1799800000_mine.js 1799900000_security.js 1800000000_changes.js 1800100000_switch.js 1800200000_status.js 1800300000_server_actions.js 1800400000_server_extras.js 1800500000_password8.js 1800600000_wipe_test.js"
SOURCE=${MIGRATION_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Obwod/main/server/pb_migrations}
# konto techniczne tylko dla tego skryptu: hasło losowane i nigdzie nie zapisywane
ADMIN=skrypt@obwod.local

fail() { echo "BŁĄD: $*" >&2; exit 1; }
[ -e /etc/pve ] && fail "to jest host Proxmox. Najpierw wejdź do kontenera: pct enter NUMER"
[ -x "$DIR/pocketbase" ] || fail "nie ma PocketBase w $DIR. Najpierw go zainstaluj (krok 1)."
command -v curl >/dev/null || { apt-get update && apt-get install -y curl; }
owner=$(stat -c %U "$DATA")
pb() {
  if [ "$owner" = "$(id -un)" ]; then "$DIR/pocketbase" "$@" --dir="$DATA"
  else runuser -u "$owner" -- "$DIR/pocketbase" "$@" --dir="$DATA"; fi
}

health() { curl -fsS "$1/api/health" >/dev/null 2>&1; }
find_url() {
  for u in ${PB_URL:-http://127.0.0.1:8090 http://127.0.0.1:8080}; do
    health "$u" && { echo "$u"; return 0; }
  done
  return 1
}

if [ -z "${SKIP_SERVICE:-}" ]; then
  mkdir -p "$DIR/pb_migrations"
  for m in $MIGRATIONS; do
    curl -fsSL -o "$DIR/pb_migrations/$m" "$SOURCE/$m"
    chmod 644 "$DIR/pb_migrations/$m"
  done
  systemctl restart pocketbase
fi
url=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
  url=$(find_url) && break
  sleep 1
done
[ -n "$url" ] || fail "serwer nie odpowiada. Zobacz: journalctl -u pocketbase -n 30"

printf 'E-mail nowego konta (sam Enter = bez konta, utworzysz w programie): '
read -r email || email=""
[ -n "$email" ] || { echo "Serwer zaktualizowany."; exit 0; }
printf 'Hasło (minimum 8 znaków, nie będzie widoczne): '
[ -t 0 ] && stty -echo
read -r pass
[ -t 0 ] && stty echo
echo
[ "${#pass}" -ge 8 ] || fail "hasło musi mieć co najmniej 8 znaków"
printf 'Rola: 1 właściciel, 2 pracownik, 3 tylko podgląd [1]: '
read -r choice || choice=""
case "${choice:-1}" in
  1) role=owner ;; 2) role=worker ;; 3) role=viewer ;;
  *) fail "wpisz 1, 2 albo 3" ;;
esac

json() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
secret=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')
pb superuser upsert "$ADMIN" "$secret" >/dev/null
token=$(printf '{"identity":"%s","password":"%s"}' "$ADMIN" "$secret" |
  curl -fsS "$url/api/collections/_superusers/auth-with-password" \
    -H 'content-type: application/json' --data-binary @- |
  sed -n 's/.*"token":"\([^"]*\)".*/\1/p')
[ -n "$token" ] || fail "nie udało się zalogować do serwera"

e=$(json "$email")
p=$(json "$pass")
printf '{"email":"%s","password":"%s","passwordConfirm":"%s","role":"%s"}' "$e" "$p" "$p" "$role" |
  curl -fsS "$url/api/collections/users/records" -H "authorization: $token" \
    -H 'content-type: application/json' --data-binary @- >/dev/null ||
  fail "konto nie powstało. Sprawdź e-mail (może już istnieje) i długość hasła."

ip=$(hostname -I 2>/dev/null | awk '{print $1}')
echo
echo "GOTOWE. W programie Obwód: Ustawienia → Synchronizacja z serwerem"
echo "  Adres serwera: ${ip:-ADRES_KONTENERA}:${url##*:}"
echo "  E-mail:        $email"
