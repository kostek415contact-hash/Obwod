#!/bin/sh
# Wywoływane przez GitHub Actions po zbudowaniu programu.
set -eu
ver=$(sed -n 's/^version: *\([0-9][0-9.]*\).*/\1/p' pubspec.yaml)
[ -n "$ver" ] || { echo "Brak wersji w pubspec.yaml"; exit 1; }
tag="v$ver"

if gh release view "$tag" >/dev/null 2>&1; then
  echo "::notice::Wydanie $tag już istnieje. Aby powstało nowe, zwiększ wersję w pubspec.yaml."
  exit 0
fi

rm -rf dist && mkdir dist
suffix=""
flags=""
if [ -z "${KEYSTORE_B64:-}" ]; then
  suffix="-TESTOWY"
  flags="--prerelease"
fi
cp build/app/outputs/flutter-apk/app-release.apk "dist/obwod-$ver$suffix.apk"
cp obwod-linux.tar.gz "dist/obwod-$ver-linux.tar.gz"
(cd dist && sha256sum obwod-* > SHA256SUMS)

awk -v h="## $ver" '$0==h{on=1;next} /^## /{on=0} on' CHANGELOG.md > notes.md
if [ -n "$suffix" ]; then
  printf '\n**APK testowe (bez stałego klucza): nie wpisuj w nim prawdziwych danych.** Zobacz README.\n' >> notes.md
fi

gh release create "$tag" dist/* --target "$GITHUB_SHA" --title "Obwód $ver" --notes-file notes.md $flags
