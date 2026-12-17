#!/bin/bash
# Build and inspect both distribution variants on a Mac with Xcode and Finder access.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(mktemp -d)
mounted=0
cleanup() {
    if [ "$mounted" = 1 ]; then
        hdiutil detach "$root/volume" || hdiutil detach -force "$root/volume"
    fi
    rm -rf "$root"
}
trap cleanup EXIT
assert() {
    local label=$1
    shift
    if "$@"; then echo "✅ $label"; else echo "❌ $label"; exit 1; fi
}
mount_dmg() {
    mkdir -p "$root/volume"
    # Mark before attaching so cleanup also handles partially successful attachment.
    mounted=1
    hdiutil attach -nobrowse -readonly -mountpoint "$root/volume" "$dmg" >/dev/null
}
unmount_dmg() {
    hdiutil detach "$root/volume" >/dev/null
    mounted=0
}
read_me_at_root() { [ -f "$root/volume/Read Me – Leia-me.rtf" ]; }
# Read the actual built version; the release-name assertion below remains independent.
built_dmg() {
    local version
    version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' build.noindex/release/Build/Products/Release/Prancheta.app/Contents/Info.plist)
    dmg="dist/Prancheta-$version.dmg"
}
PRANCHETA_PLAIN_DMG=1 scripts/build-dmg.sh
built_dmg
mount_dmg
assert 'plain dmg: Read Me – Leia-me at root' read_me_at_root
unmount_dmg
PRANCHETA_PLAIN_DMG=0 scripts/build-dmg.sh
built_dmg
mount_dmg
assert 'dmg: Read Me – Leia-me at root' read_me_at_root
textutil -convert txt -stdout "$root/volume/Read Me – Leia-me.rtf" > "$root/readme.txt"
assert 'dmg background has 8 sentences in order' python3 - <<'PYCODE'
from pathlib import Path
source = Path('Tools/make-dmg-background.swift').read_text()
sentences = [
    'Drag Prancheta to Applications',
    'Arraste a Prancheta para Aplicativos',
    'If your Mac says one already exists, choose Replace.',
    'Se o Mac avisar que já existe uma, escolha Substituir.',
    'Quit Prancheta before replacing. Your history and settings stay.',
    'Feche a Prancheta antes de substituir. Seu histórico e suas configurações continuam.',
    'macOS blocked it? System Settings → Privacy & Security → Open Anyway',
    'O macOS bloqueou? Ajustes do Sistema → Privacidade e Segurança → Abrir Mesmo Assim',
]
position = 0
for sentence in sentences:
    position = source.index('"' + sentence + '"', position) + len(sentence) + 2
PYCODE
readme_check() {
    python3 - "$root/readme.txt" "$1" <<'PYCODE'
import sys
from pathlib import Path
t = Path(sys.argv[1]).read_text()
check = sys.argv[2]
en, pt = t.split('Português — Na primeira abertura', 1)
command = 'curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | bash'
checks = {
    'accents': 'Privacidade e Segurança' in pt and 'Ajustes do Sistema' in pt,
    'order': t.index('English — First opening') < t.index('Português — Na primeira abertura'),
    'notarization': all(x in en for x in ['not notarized by Apple', 'paid Apple Developer Program']) and all(x in pt for x in ['notarização da Apple', 'conta paga de desenvolvedor']),
    'steps': all(x in en for x in ['Open Prancheta once and close the warning', 'System Settings → Privacy & Security', 'Open Anyway']) and all(x in pt for x in ['Tente abrir a Prancheta uma vez e feche o aviso', 'Ajustes do Sistema → Privacidade e Segurança', 'Abrir Mesmo Assim']),
    'xattr': all('xattr -dr com.apple.quarantine /Applications/Prancheta.app' in section for section in [en, pt]),
    'installer': all(command in section for section in [en, pt]) and 'does not hit this warning' in en and 'não passa por esse aviso' in pt,
    'site': all('https://lucasruon.github.io/prancheta/' in section for section in [en, pt]),
}
sys.exit(0 if checks[check] else 1)
PYCODE
}
assert 'dmg: accents decode correctly' readme_check accents
assert 'dmg: English section before Portuguese' readme_check order
assert 'dmg: both sections explain notarization' readme_check notarization
assert 'dmg: both sections give Open Anyway steps' readme_check steps
assert 'dmg: has xattr command' readme_check xattr
assert 'dmg: has Terminal installer command' readme_check installer
assert 'dmg: has site address' readme_check site
assert 'dmg: named Prancheta-1.6.dmg' test -f dist/Prancheta-1.6.dmg
unmount_dmg
