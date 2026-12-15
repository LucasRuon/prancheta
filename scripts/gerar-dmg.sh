#!/bin/bash
# Compila a Prancheta em modo Release e empacota num .dmg com atalho para Aplicativos.
# Uso: scripts/gerar-dmg.sh   →   dist/Prancheta-<versão>.dmg
set -euo pipefail
cd "$(dirname "$0")/.."

DERIVED=build.noindex/release
APP="$DERIVED/Build/Products/Release/Prancheta.app"

echo "▶ Compilando (Release)…"
xcodebuild -project Prancheta.xcodeproj -scheme Prancheta -configuration Release \
    -derivedDataPath "$DERIVED" -destination 'generic/platform=macOS' \
    CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build -quiet

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="dist/Prancheta-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

# Assinatura estável: com um certificado fixo, o macOS reconhece a Prancheta como o
# mesmo app em toda versão e mantém a permissão de Acessibilidade depois de
# atualizar. Sem ele, a assinatura é ad-hoc (identifica o app pelo hash do binário,
# que muda a cada build, e a permissão precisa ser refeita a cada versão).
# Crie o certificado uma vez com scripts/criar-certificado.sh.
IDENTITY="Prancheta Code Signing"
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
    echo "▶ Assinando com \"$IDENTITY\"…"
    codesign --force --deep --options runtime -s "$IDENTITY" "$APP"
else
    echo "⚠ Certificado \"$IDENTITY\" não encontrado: assinatura ad-hoc (quem atualizar" >&2
    echo "  terá de refazer a permissão de Acessibilidade). Veja scripts/criar-certificado.sh." >&2
fi

echo "▶ Conferindo assinatura…"
codesign --verify --deep --strict "$APP"
codesign -d -r- "$APP" 2>&1 | sed -n 's/^designated => /  requisito: /p'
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

# Janela com fundo (seta + "escolha Substituir") e ícones no lugar. Usa o Finder
# para gravar a aparência; se não der (sem sessão gráfica, sem permissão de
# automação), cai no .dmg simples, que funciona igual.
pretty_dmg() {
    local work rw device
    work=$(mktemp -d); rw="$work/Prancheta.rw.dmg"
    swift Tools/make-dmg-background.swift "$work" >/dev/null 2>&1 || return 1
    tiffutil -cathidpicheck "$work/bg.png" "$work/bg@2x.png" -out "$work/bg.tiff" >/dev/null 2>&1 || return 1
    mkdir "$STAGE/.background" && cp "$work/bg.tiff" "$STAGE/.background/bg.tiff"
    [ -e /Volumes/Prancheta ] && { echo "  (já existe um volume 'Prancheta' montado; ejete e rode de novo para o .dmg com fundo)"; return 1; }
    hdiutil create -volname Prancheta -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$rw" >/dev/null 2>&1 || return 1
    device=$(hdiutil attach -readwrite -noverify -noautoopen "$rw" 2>/dev/null | awk '/^\/dev\//{d=$1} END{print d}')
    [ -n "$device" ] || return 1
    local ok=0 pass
    # Duas passadas: na primeira, o Finder cria a janela e sobrescreve o tamanho;
    # na segunda, o tamanho e a aparência ficam gravados.
    for pass in 1 2; do
    if osascript >/dev/null 2>&1 <<'APPLESCRIPT'
tell application "Finder"
    tell disk "Prancheta"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 860, 592}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set background picture of viewOptions to file ".background:bg.tiff"
        set position of item "Prancheta.app" of container window to {170, 190}
        set position of item "Applications" of container window to {490, 190}
        update without registering applications
        delay 2
        close
    end tell
end tell
APPLESCRIPT
    then ok=1; else ok=0; break; fi
    done
    sync
    local tries=0
    until hdiutil detach "$device" >/dev/null 2>&1; do
        tries=$((tries + 1)); [ $tries -ge 5 ] && { hdiutil detach -force "$device" >/dev/null 2>&1; break; }
        sleep 2
    done
    [ $ok -eq 1 ] || { rm -rf "$work"; return 1; }
    hdiutil convert "$rw" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG" >/dev/null 2>&1 || { rm -rf "$work"; return 1; }
    rm -rf "$work"
}

if pretty_dmg; then
    echo "  (janela com fundo e instruções)"
else
    echo "  (não deu para montar a janela com fundo; gerando o .dmg simples)"
    rm -rf "$STAGE/.background" "$DMG"
    hdiutil create -volname "Prancheta" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
fi

shasum -a 256 "$DMG" | awk '{print $1}' > "$DMG.sha256"
echo "✔ $DMG ($(du -h "$DMG" | cut -f1))"
echo "  SHA-256: $(cat "$DMG.sha256")  (publique junto com o .dmg na release)"
