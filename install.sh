#!/bin/bash
# Instala ou atualiza a Prancheta a partir da última release do GitHub.
#
#   curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | bash
#
# Por quê: a Prancheta não é notarizada pela Apple, então o .dmg baixado pelo
# navegador chega marcado com quarentena e o macOS bloqueia a primeira abertura.
# O curl não marca o arquivo, e o script faz as conferências que o Gatekeeper
# faria: hash da release e assinatura com o certificado da Prancheta.
#
# Variáveis opcionais:
#   PRANCHETA_VERSION=1.4   força a instalação dessa versão, mesmo se já instalada
#   PRANCHETA_NO_OPEN=1     não abre o app no fim
set -euo pipefail

REPO="LucasRuon/prancheta"
BUNDLE_ID="com.lucasruon.Prancheta"
DEST="/Applications/Prancheta.app"
# Requisito de assinatura das releases (codesign -d -r- no app publicado). Se o
# certificado mudar (ex.: Developer ID), atualize aqui junto com scripts/gerar-dmg.sh.
REQUIREMENT='identifier "com.lucasruon.Prancheta" and certificate root = H"935d05b9da29e1785bc74163d53764ff2433260c"'

info() { printf '\033[1m▶ %s\033[0m\n' "$1"; }
fail() { printf '\033[31m✘ %s\033[0m\n' "$1" >&2; exit 1; }

# Compara cada parte como número, como em AppVersion.swift (1.10 > 1.9 e 1.4 = 1.4.0).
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

# Tudo dentro de main: se o download do script for cortado no meio, o bash não
# executa um pedaço solto.
main() {
    [ "$(uname -s)" = "Darwin" ] || fail "A Prancheta só roda no macOS."

    local tag
    if [ -n "${PRANCHETA_VERSION:-}" ]; then
        tag="v${PRANCHETA_VERSION#v}"
    else
        info "Procurando a última versão…"
        # O GitHub redireciona /releases/latest para /releases/tag/<tag>; não usa a
        # API, que tem limite de requisições sem login.
        tag=$(curl -fsSLo /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest")
        tag=${tag##*/}
        [[ "$tag" == v* ]] || fail "Não encontrei a última release em github.com/$REPO."
    fi
    local version=${tag#v}
    local numeric_version='^[0-9]+([.][0-9]+)*$'
    [[ "$version" =~ $numeric_version ]] || fail "Versão inválida: $version."

    if [ -z "${PRANCHETA_VERSION:-}" ] && [ -d "$DEST" ]; then
        local installed comparison
        installed=$(plutil -extract CFBundleShortVersionString raw "$DEST/Contents/Info.plist" 2>/dev/null) \
            || fail "Não consegui ler a versão instalada em $DEST."
        [[ "$installed" =~ $numeric_version ]] || fail "Versão instalada inválida: $installed."
        comparison=$(compare_versions "$installed" "$version")
        case "$comparison" in
            0) info "A Prancheta $installed já está atualizada."; return 0 ;;
            1) info "A Prancheta $installed é mais recente que a versão publicada ($version). Mantendo a instalada."; return 0 ;;
            -1) info "Atualizando a Prancheta de $installed para ${version}…" ;;
        esac
    fi

    local base="https://github.com/$REPO/releases/download/$tag"
    local dmg_name="Prancheta-$version.dmg"

    TMP=$(mktemp -d)
    MOUNT="$TMP/volume"
    trap 'status=$?; cleanup; exit $status' EXIT

    info "Baixando a Prancheta ${version}…"
    curl -fL --progress-bar -o "$TMP/$dmg_name" "$base/$dmg_name" \
        || fail "Não consegui baixar $dmg_name (a versão $version existe?)."
    curl -fsSL -o "$TMP/$dmg_name.sha256" "$base/$dmg_name.sha256" \
        || fail "A release $tag não tem o arquivo $dmg_name.sha256."

    info "Conferindo o arquivo…"
    local expected actual
    expected=$(awk '{print $1; exit}' "$TMP/$dmg_name.sha256")
    actual=$(shasum -a 256 "$TMP/$dmg_name" | awk '{print $1}')
    [ "$expected" = "$actual" ] || fail "O hash do .dmg não confere com o da release. Nada foi instalado."

    mkdir "$MOUNT"
    hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MOUNT" "$TMP/$dmg_name" >/dev/null 2>&1 \
        || fail "Não consegui abrir o .dmg."
    MOUNTED=1
    local app="$MOUNT/Prancheta.app"
    [ -d "$app" ] || fail "O .dmg não contém a Prancheta.app."

    codesign --verify --deep --strict -R="$REQUIREMENT" "$app" 2>/dev/null \
        || fail "A assinatura do app não é a da Prancheta. Nada foi instalado."

    local min_os current_os
    min_os=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist" 2>/dev/null || echo 0)
    current_os=$(sw_vers -productVersion)
    if [ "$(printf '%s\n%s\n' "$min_os" "$current_os" | sort -V | head -1)" != "$min_os" ]; then
        fail "A Prancheta $version precisa do macOS $min_os ou mais novo (este Mac tem o $current_os)."
    fi

    if pgrep -xq Prancheta; then
        info "Fechando a Prancheta aberta…"
        osascript -e "quit app id \"$BUNDLE_ID\"" >/dev/null 2>&1 || true
        local i
        for i in $(seq 1 20); do pgrep -xq Prancheta || break; sleep 0.5; done
        pgrep -xq Prancheta && fail "A Prancheta não fechou. Feche o app e rode o comando de novo."
    fi

    # /Applications costuma aceitar escrita de administradores; se não aceitar,
    # o sudo pede a senha (lê do terminal, mesmo com o script vindo pelo pipe).
    local sudo=""
    if [ ! -w /Applications ] || { [ -e "$DEST" ] && [ ! -w "$DEST" ]; }; then
        info "Pedindo a senha de administrador para gravar em Aplicativos…"
        sudo="sudo"
    fi

    info "Instalando em Aplicativos…"
    # Copia ao lado e troca no fim: se a cópia falhar, a versão antiga fica intacta.
    $sudo rm -rf "$DEST.novo"
    $sudo ditto "$app" "$DEST.novo"
    $sudo rm -rf "$DEST"
    $sudo mv "$DEST.novo" "$DEST"
    # O arquivo veio pelo curl e não tem quarentena; garante caso algum app a tenha posto.
    $sudo xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

    printf '\033[32m✔ Prancheta %s instalada em %s\033[0m\n' "$version" "$DEST"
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
