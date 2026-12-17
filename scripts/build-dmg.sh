#!/bin/bash
# Build a Release DMG, preserving a stable signing identity when available.
# Usage: scripts/build-dmg.sh; PRANCHETA_PLAIN_DMG=1 bypasses Finder styling,
# PRANCHETA_REQUIRE_STYLED_DMG=1 fails instead of falling back to a plain DMG.
set -euo pipefail
cd "$(dirname "$0")/.."

DERIVED=build.noindex/release
APP="$DERIVED/Build/Products/Release/Prancheta.app"

# Remove the previous bundle so obsolete localization folders cannot survive a build.
rm -rf "$APP"

echo "▶ Building (Release)…"
xcodebuild -project Prancheta.xcodeproj -scheme Prancheta -configuration Release \
    -derivedDataPath "$DERIVED" -destination 'generic/platform=macOS' \
    CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build -quiet

# Only the supported languages and the shared Base resources may ship.
while IFS= read -r -d '' localization; do
    case "${localization##*/}" in
        en.lproj|pt.lproj|Base.lproj) ;;
        *) echo "✘ Unexpected localization in the built app: $localization" >&2; exit 1 ;;
    esac
done < <(find "$APP" -name '*.lproj' -print0)

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="dist/Prancheta-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

IDENTITY="Prancheta Code Signing"
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
    echo "▶ Signing with \"$IDENTITY\"…"
    codesign --force --deep --options runtime -s "$IDENTITY" "$APP"
else
    echo "⚠ Certificate \"$IDENTITY\" not found: ad-hoc signing (updating users" >&2
    echo "  must grant Accessibility permission again). See scripts/create-certificate.sh." >&2
fi

echo "▶ Verifying signature…"
codesign --verify --deep --strict "$APP"
codesign -d -r- "$APP" 2>&1 | sed -n 's/^designated => /  requirement: /p'
if codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q "get-task-allow"; then
    echo "✘ The app has get-task-allow enabled; do not publish this build." >&2
    exit 1
fi

echo "▶ Building the .dmg…"
mkdir -p dist
cp -R "$APP" "$STAGE/"
cp "scripts/dmg/Read Me – Leia-me.rtf" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"

pretty_dmg() {
    local work rw device
    work=$(mktemp -d); rw="$work/Prancheta.rw.dmg"
    swift Tools/make-dmg-background.swift "$work" >/dev/null 2>&1 || return 1
    tiffutil -cathidpicheck "$work/bg.png" "$work/bg@2x.png" -out "$work/bg.tiff" >/dev/null 2>&1 || return 1
    mkdir "$STAGE/.background" && cp "$work/bg.tiff" "$STAGE/.background/bg.tiff"
    [ -e /Volumes/Prancheta ] && { echo "  (a 'Prancheta' volume is already mounted; eject it and retry for the styled DMG)"; return 1; }
    hdiutil create -volname Prancheta -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$rw" >/dev/null 2>&1 || return 1
    device=$(hdiutil attach -readwrite -noverify -noautoopen "$rw" 2>/dev/null | awk '/^\/dev\//{d=$1} END{print d}')
    [ -n "$device" ] || return 1
    local ok=0 pass
    for pass in 1 2; do
    if osascript >/dev/null 2>&1 <<'APPLESCRIPT'
tell application "Finder"
    tell disk "Prancheta"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 100, 1040, 732}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set background picture of viewOptions to file ".background:bg.tiff"
        set position of item "Prancheta.app" of container window to {160, 190}
        set position of item "Applications" of container window to {490, 190}
        set position of item "Read Me – Leia-me.rtf" of container window to {700, 190}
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

if [ "${PRANCHETA_PLAIN_DMG:-}" != 1 ] && pretty_dmg; then
    echo "  (window with background and instructions)"
else
    if [ "${PRANCHETA_REQUIRE_STYLED_DMG:-}" = 1 ]; then
        echo "✘ The styled DMG window could not be built; refusing a plain DMG for release." >&2
        exit 1
    fi
    echo "  (background window unavailable or bypassed; creating a plain DMG)"
    rm -rf "$STAGE/.background" "$DMG"
    hdiutil create -volname "Prancheta" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
fi

shasum -a 256 "$DMG" | awk '{print $1}' > "$DMG.sha256"
echo "✔ $DMG ($(du -h "$DMG" | cut -f1))"
echo "  SHA-256: $(cat "$DMG.sha256")  (publish alongside the .dmg in the release)"
