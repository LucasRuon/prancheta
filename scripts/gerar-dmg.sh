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
    CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build -quiet

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="dist/Prancheta-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

echo "▶ Conferindo assinatura…"
codesign --verify --deep --strict "$APP"
# get-task-allow é só para depurar: com ela, outro processo pode se anexar ao
# app e usar as permissões dele (Acessibilidade, Gravação de Tela).
if codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q "get-task-allow"; then
    echo "✘ O app saiu com a permissão get-task-allow; não publique este build." >&2
    exit 1
fi

echo "▶ Montando o .dmg…"
mkdir -p dist
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Prancheta" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null

shasum -a 256 "$DMG" | awk '{print $1}' > "$DMG.sha256"
echo "✔ $DMG ($(du -h "$DMG" | cut -f1))"
echo "  SHA-256: $(cat "$DMG.sha256")  (publique junto com o .dmg na release)"
