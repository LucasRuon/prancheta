#!/bin/bash
# Install the latest release using its checksum and pinned signing requirement.
# curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | bash
# PRANCHETA_VERSION pins a version; PRANCHETA_NO_OPEN suppresses launching.
set -euo pipefail

# The first nonempty locale variable decides the message language.
INSTALLER_LOCALE=${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}
message() {
    case "$INSTALLER_LOCALE" in
        pt*) printf '%s' "$2" ;;
        *) printf '%s' "$1" ;;
    esac
}

REPO="LucasRuon/prancheta"
BUNDLE_ID="com.lucasruon.Prancheta"
DEST="/Applications/Prancheta.app"
REQUIREMENT='identifier "com.lucasruon.Prancheta" and certificate root = H"935d05b9da29e1785bc74163d53764ff2433260c"'

info() { printf '\033[1m▶ %s\033[0m\n' "$1"; }
fail() { printf '\033[31m✘ %s\033[0m\n' "$1" >&2; exit 1; }

# Compare numeric components: 1.10 > 1.9 and 1.4 = 1.4.0.
compare_versions() {
    awk -v a="$1" -v b="$2" 'BEGIN {
        n = split(a, x, /[.]/)
        m = split(b, y, /[.]/)
        for (i = 1; i <= n || i <= m; i++) {
            if (x[i] + 0 < y[i] + 0) { print -1; exit }
            if (x[i] + 0 > y[i] + 0) { print 1; exit }
        }
        print 0
    }'
}

# Keep execution together so a truncated download cannot run a partial installer.
main() {
    [ "$(uname -s)" = "Darwin" ] || fail "$(message "Prancheta only runs on macOS." "A Prancheta só roda no macOS.")"

    local tag
    if [ -n "${PRANCHETA_VERSION:-}" ]; then
        tag="v${PRANCHETA_VERSION#v}"
    else
        info "$(message "Looking for the latest version…" "Procurando a última versão…")"
        tag=$(curl -fsSLo /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest")
        tag=${tag##*/}
        [[ "$tag" == v* ]] || fail "$(message "Could not find the latest release at github.com/$REPO." "Não encontrei a última release em github.com/$REPO.")"
    fi
    local version=${tag#v}
    local numeric_version='^[0-9]+([.][0-9]+)*$'
    [[ "$version" =~ $numeric_version ]] || fail "$(message "Invalid version: $version." "Versão inválida: $version.")"

    if [ -z "${PRANCHETA_VERSION:-}" ] && [ -d "$DEST" ]; then
        local installed comparison
        installed=$(plutil -extract CFBundleShortVersionString raw "$DEST/Contents/Info.plist" 2>/dev/null) \
            || fail "$(message "Could not read the installed version at $DEST." "Não consegui ler a versão instalada em $DEST.")"
        [[ "$installed" =~ $numeric_version ]] || fail "$(message "Invalid installed version: $installed." "Versão instalada inválida: $installed.")"
        comparison=$(compare_versions "$installed" "$version")
        case "$comparison" in
            0) info "$(message "Prancheta $installed is already up to date." "A Prancheta $installed já está atualizada.")"; return 0 ;;
            1) info "$(message "Prancheta $installed is newer than the published version ($version). Keeping the installed version." "A Prancheta $installed é mais recente que a versão publicada ($version). Mantendo a instalada.")"; return 0 ;;
            -1) info "$(message "Updating Prancheta from $installed to ${version}…" "Atualizando a Prancheta de $installed para ${version}…")" ;;
        esac
    fi

    local base="https://github.com/$REPO/releases/download/$tag"
    local dmg_name="Prancheta-$version.dmg"

    TMP=$(mktemp -d)
    MOUNT="$TMP/volume"
    trap 'status=$?; cleanup; exit $status' EXIT

    info "$(message "Downloading Prancheta ${version}…" "Baixando a Prancheta ${version}…")"
    curl -fL --progress-bar -o "$TMP/$dmg_name" "$base/$dmg_name" \
        || fail "$(message "Could not download $dmg_name (does version $version exist?)." "Não consegui baixar $dmg_name (a versão $version existe?).")"
    curl -fsSL -o "$TMP/$dmg_name.sha256" "$base/$dmg_name.sha256" \
        || fail "$(message "Release $tag has no $dmg_name.sha256 file." "A release $tag não tem o arquivo $dmg_name.sha256.")"

    info "$(message "Verifying the file…" "Conferindo o arquivo…")"
    local expected actual
    expected=$(awk '{print $1; exit}' "$TMP/$dmg_name.sha256")
    actual=$(shasum -a 256 "$TMP/$dmg_name" | awk '{print $1}')
    [ "$expected" = "$actual" ] || fail "$(message "The DMG hash does not match the release. Nothing was installed." "O hash do .dmg não confere com o da release. Nada foi instalado.")"

    mkdir "$MOUNT"
    hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MOUNT" "$TMP/$dmg_name" >/dev/null 2>&1 \
        || fail "$(message "Could not open the DMG." "Não consegui abrir o .dmg.")"
    MOUNTED=1
    local app="$MOUNT/Prancheta.app"
    [ -d "$app" ] || fail "$(message "The DMG does not contain Prancheta.app." "O .dmg não contém a Prancheta.app.")"

    codesign --verify --deep --strict -R="$REQUIREMENT" "$app" 2>/dev/null \
        || fail "$(message "The app signature does not match Prancheta. Nothing was installed." "A assinatura do app não é a da Prancheta. Nada foi instalado.")"

    local min_os current_os
    min_os=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist" 2>/dev/null || echo 0)
    current_os=$(sw_vers -productVersion)
    if [ "$(printf '%s\n%s\n' "$min_os" "$current_os" | sort -V | head -1)" != "$min_os" ]; then
        fail "$(message "Prancheta $version requires macOS $min_os or newer (this Mac runs $current_os)." "A Prancheta $version precisa do macOS $min_os ou mais novo (este Mac tem o $current_os).")"
    fi

    if pgrep -xq Prancheta; then
        info "$(message "Quitting the running Prancheta…" "Fechando a Prancheta aberta…")"
        osascript -e "quit app id \"$BUNDLE_ID\"" >/dev/null 2>&1 || true
        local i
        for i in $(seq 1 20); do pgrep -xq Prancheta || break; sleep 0.5; done
        pgrep -xq Prancheta && fail "$(message "Prancheta did not quit. Quit the app and run the command again." "A Prancheta não fechou. Feche o app e rode o comando de novo.")"
    fi

    local sudo=""
    if [ ! -w /Applications ] || { [ -e "$DEST" ] && [ ! -w "$DEST" ]; }; then
        info "$(message "Requesting the administrator password to write to Applications…" "Pedindo a senha de administrador para gravar em Aplicativos…")"
        sudo="sudo"
    fi

    info "$(message "Installing in Applications…" "Instalando em Aplicativos…")"
    # Copy beside the destination before replacing the installed app.
    $sudo rm -rf "$DEST.novo"
    $sudo ditto "$app" "$DEST.novo"
    $sudo rm -rf "$DEST"
    $sudo mv "$DEST.novo" "$DEST"
    $sudo xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

    printf '\033[32m✔ %s\033[0m\n' "$(message "Prancheta $version installed at $DEST" "Prancheta $version instalada em $DEST")"
    if [ -z "${PRANCHETA_NO_OPEN:-}" ]; then
        open "$DEST"
    fi
}

cleanup() {
    if [ -n "${MOUNTED:-}" ]; then
        hdiutil detach -quiet "$MOUNT" || hdiutil detach -quiet -force "$MOUNT" || true
    fi
    [ -n "${TMP:-}" ] && rm -rf "$TMP"
}

main "$@"
