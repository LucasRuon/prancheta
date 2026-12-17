#!/bin/bash
# Exercise install decisions in a temporary directory without network or real app access.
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
        echo "Failure: installed=$installed, latest=$latest, requested=$pin (exit $result, expected $expected)"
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


check_language() {
    local label=$1 expected=$2
    shift 2
    (
        unset LC_ALL LC_MESSAGES LANG
        if [ "$#" -gt 0 ]; then export "$@"; fi
        rm -rf "$TEST_APP"
        check absent 1.4.3 "$download"
        # The other language must not appear: an installer that printed both would pass otherwise.
        case "$expected" in
            Downloading*) unexpected='Baixando a Prancheta' ;;
            *) unexpected='Downloading Prancheta' ;;
        esac
        if ! grep -Fq "$expected" "$root/log" || grep -Fq "$unexpected" "$root/log"; then
            cat "$root/log"
            echo "❌ $label"
            exit 1
        fi
    ) || { echo "❌ $label"; exit 1; }
    echo "✅ $label"
}
check_language 'installer lang: LANG=pt_BR.UTF-8 is pt' 'Baixando a Prancheta' LANG=pt_BR.UTF-8
check_language 'installer lang: LANG=en_US.UTF-8 is en' 'Downloading Prancheta' LANG=en_US.UTF-8
check_language 'installer lang: nothing set is en' 'Downloading Prancheta'
check_language 'installer lang: LC_ALL=en_US wins over LANG' 'Downloading Prancheta' LC_ALL=en_US.UTF-8 LANG=pt_BR.UTF-8
check_language 'installer lang: LC_ALL=pt_PT.UTF-8 is pt' 'Baixando a Prancheta' LC_ALL=pt_PT.UTF-8
check_language 'installer lang: LC_MESSAGES=pt_BR beats LANG' 'Baixando a Prancheta' LC_MESSAGES=pt_BR.UTF-8 LANG=en_US.UTF-8
echo "Installer tests passed"
