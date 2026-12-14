#!/bin/bash
# Compila a Prancheta em modo Release e empacota num .dmg com atalho para Aplicativos.
# Uso: scripts/gerar-dmg.sh   →   dist/Prancheta-<versão>.dmg
set -euo pipefail
cd "$(dirname "$0")/.."

DERIVED=build/release
APP="$DERIVED/Build/Products/Release/Prancheta.app"

echo "▶ Compilando (Release)…"
xcodebuild -project Prancheta.xcodeproj -scheme Prancheta -configuration Release \
    -derivedDataPath "$DERIVED" -destination 'generic/platform=macOS' \
    CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build -quiet

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="dist/Prancheta-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

echo "▶ Conferindo assinatura…"
codesign --verify --deep --strict "$APP"

echo "▶ Montando o .dmg…"
mkdir -p dist
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Prancheta" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null

echo "✔ $DMG ($(du -h "$DMG" | cut -f1))"
