#!/bin/bash
# Executa a decisão do instalador num diretório temporário, sem rede ou acesso ao app real.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
TEST_APP="$root/Prancheta.app"
sed 's|^DEST=.*|DEST="$TEST_APP"|' install.sh > "$root/install.sh"
download=71

check() {
    local installed=$1 latest=$2 expected=$3 pin=${4:-}
    local target=${pin:-$latest}
    local plist="$TEST_APP/Contents/Info.plist" result
    if [ "$installed" != absent ]; then
        mkdir -p "$TEST_APP/Contents"
        plutil -create xml1 "$plist"
        plutil -insert CFBundleShortVersionString -string "$installed" "$plist"
    fi
    set +e
    (
        set -e
        PRANCHETA_VERSION="$pin"
        curl() {
            case "$*" in
                */releases/latest) printf 'https://github.com/LucasRuon/prancheta/releases/tag/v%s' "$latest" ;;
                */Prancheta-"${target#v}".dmg) exit "$download" ;;
                *) exit 2 ;;
            esac
        }
        source "$root/install.sh"
    ) > "$root/log" 2>&1
    result=$?
    set -e
    if [ "$result" != "$expected" ]; then
        cat "$root/log"
        echo "Falha com instalada=$installed, última=$latest, solicitada=$pin (saída $result, esperada $expected)"
        exit 1
    fi
}

check absent 1.4.3 "$download"
check 1.4.2 1.4.3 "$download"
check 1.4.3 1.4.3 0
check 1.5 1.4.3 0
check 1.4 1.4.0 0
check 1.9 1.10 "$download"
check 1.10 1.9 0
check 1.4.3 1.4.3 "$download" v1.4.2
check 1.4.3 1.4.3 "$download" 1.4.3
check 1.4.3 invalid 1
check invalid 1.4.3 1
echo "Testes do instalador passaram"
