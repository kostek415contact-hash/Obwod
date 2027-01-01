#!/bin/sh
# Wywoływane przez GitHub Actions po zbudowaniu programu.
set -eu
ver=$(sed -n 's/^version: *\([0-9][0-9.]*\).*/\1/p' pubspec.yaml)
[ -n "$ver" ] || { echo "Brak wersji w pubspec.yaml"; exit 1; }
tag="v$ver"

if [ "${GITHUB_REF:-}" != refs/heads/test ] && gh release view "$tag" >/dev/null 2>&1; then
  echo "::notice::Wydanie $tag już istnieje. Aby powstało nowe, zwiększ wersję w pubspec.yaml."
  exit 0
fi

# pliki z poprzednich zadań leżą w dist/
# uprawnienia serwera: stąd bierze je tools/serwer-auto.sh
tar -czf dist/obwod-serwer.tar.gz -C server/pb_migrations .
(cd dist && sha256sum obwod-* > SHA256SUMS)

awk -v h="## $ver" '$0==h{on=1;next} /^## /{on=0} on' CHANGELOG.md > notes.md
# Wersja testowa: jedno wydanie „testowa”, podmieniane przy każdej zmianie.
# Jako prerelease nie rusza „latest”, więc główny program go nie widzi.
if [ "${GITHUB_REF:-}" = refs/heads/test ]; then
  gh release delete testowa --yes --cleanup-tag >/dev/null 2>&1 || true
  gh release create testowa dist/* --target "$GITHUB_SHA" \
    --title "Obwód TEST $ver.$GITHUB_RUN_NUMBER" --notes-file notes.md \
    --prerelease --latest=false
  exit 0
fi
# Wydanie nie jest "prerelease": aktualizator czyta releases/latest.
for f in dist/*-TESTOWY.apk; do
  [ -e "$f" ] || continue
  printf '\n**APK testowe (bez stałego klucza): nie wpisuj w nim prawdziwych danych.** Zobacz README.\n' >> notes.md
done

gh release create "$tag" dist/* --target "$GITHUB_SHA" --title "Obwód $ver" --notes-file notes.md --latest
