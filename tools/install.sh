#!/bin/sh
# Instalacja dla bieżącego użytkownika. Uruchom z rozpakowanego katalogu "bundle".
set -e
src=$(cd "$(dirname "$0")" && pwd)
[ -x "$src/obwod" ] || { echo "Brak programu w $src"; exit 1; }
dst="$HOME/.local/opt/obwod"
mkdir -p "$(dirname "$dst")" "$HOME/.local/share/applications"
rm -rf "$dst.new" "$dst.old"
cp -r "$src" "$dst.new"
# podmiana dopiero po udanym skopiowaniu
if [ -e "$dst" ]; then mv "$dst" "$dst.old"; fi
mv "$dst.new" "$dst"
rm -rf "$dst.old"
cat > "$HOME/.local/share/applications/pl.obwod.obwod.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Obwód
Comment=Program dla elektryka
Exec="$dst/obwod"
Icon=$dst/obwod.svg
Categories=Office;
StartupWMClass=pl.obwod.obwod
EOF
echo "Zainstalowano. Program jest w menu jako Obwód."
