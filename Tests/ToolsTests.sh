#!/bin/bash
# Runs the repository checkers against the fixtures in Tests/fixtures and
# prints one ✅/❌ line per assertion. Add a new checker as one more block.
cd "$(dirname "$0")/.."
FIXTURES=Tests/fixtures
failures=0

check() { # check <label> <condition result 0/1>
    if [ "$2" -eq 0 ]; then echo "✅ $1"; else echo "❌ $1"; failures=$((failures + 1)); fi
}

# expect_failure <label> <text the output must contain> <command...>: exit 1 and the text.
expect_failure() {
    local label=$1 needle=$2
    shift 2
    local output code
    output=$("$@" 2>&1)
    code=$?
    if [ "$code" -eq 1 ] && grep -qF -- "$needle" <<<"$output"; then check "$label" 0
    else check "$label" 1; echo "   exit $code, output: $output"; fi
}

# expect_success <label> <command...>: exit 0.
expect_success() {
    local label=$1
    shift
    local output
    if output=$("$@" 2>&1); then check "$label" 0; else check "$label" 1; echo "   output: $output"; fi
}

# String Catalog check (C8).
expect_failure "catalog check fails on missing pt-BR" "'Untranslated key'" \
    python3 Tools/check-localizations.py "$FIXTURES/catalogs/missing-pt-BR.xcstrings"
expect_failure "catalog check fails on stale key" "'Removed from the code': stale" \
    python3 Tools/check-localizations.py "$FIXTURES/catalogs/stale.xcstrings"
expect_failure "catalog check fails on swapped placeholders" "'%lld items pinned to “%@”': pt placeholders differ" \
    python3 Tools/check-localizations.py "$FIXTURES/catalogs/swapped-placeholders.xcstrings"
expect_success "catalog check accepts reordered %n\$ and plural one" \
    python3 Tools/check-localizations.py "$FIXTURES/catalogs/placeholders-ok.xcstrings"

# Hard-coded Portuguese literal check (C9).
expect_failure "literal check flags accented literal" "AccentedLiteral.swift:4" \
    python3 Tools/check-hardcoded-strings.py "$FIXTURES/hardcoded/AccentedLiteral.swift"
expect_success "literal check ignores comments" \
    python3 Tools/check-hardcoded-strings.py "$FIXTURES/hardcoded/AccentsInComments.swift"

# Comments and messages (C41, C43); diagnostics must identify the source line.
expect_failure "comment check flags Portuguese comment" "Portuguese.swift:1:" \
    python3 Tools/check-comments.py "$FIXTURES/comments/Portuguese.swift"
expect_failure "message check flags Portuguese message" "Portuguese.swift:4:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.swift"
expect_success "comment check accepts English comments" \
    python3 Tools/check-comments.py "$FIXTURES/comments/English.swift" "$FIXTURES/comments/English.py" "$FIXTURES/comments/English.sh"
expect_success "message check accepts English messages and Portuguese data" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/English.swift" "$FIXTURES/comments/English.py" "$FIXTURES/comments/English.sh"
for language in py sh; do
    expect_failure "comment check flags Portuguese in $language" "Portuguese.$language:" \
        python3 Tools/check-comments.py "$FIXTURES/comments/Portuguese.$language"
    expect_failure "message check flags Portuguese in $language" "Portuguese.$language:3:" \
        python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.$language"
done

# Every form is checked separately by its diagnostic line, not just file failure.
expect_failure "message check scans Swift interpolation" "Portuguese.swift:8:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.swift"
expect_failure "message check scans Swift multiline strings" "Portuguese.swift:9:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.swift"
expect_failure "comment check scans Swift block comments" "Portuguese.swift:2:" \
    python3 Tools/check-comments.py "$FIXTURES/comments/Portuguese.swift"
expect_failure "comment check scans Swift doc comments" "Portuguese.swift:3:" \
    python3 Tools/check-comments.py "$FIXTURES/comments/Portuguese.swift"
expect_failure "message check scans Python concatenation" "Portuguese.py:4:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.py"
expect_failure "message check scans Python format calls" "Portuguese.py:5:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.py"
expect_failure "message check joins Python arguments" "Portuguese.py:6:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.py"
expect_failure "message check joins unquoted shell arguments" "Portuguese.sh:5:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.sh"
expect_failure "message check joins quoted shell arguments" "Portuguese.sh:6:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.sh"
expect_failure "message check scans shell continuations" "Portuguese.sh:7:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.sh"

expect_failure "message check joins Swift arguments" "Portuguese.swift:12:" \
    python3 Tools/check-comments.py --messages "$FIXTURES/comments/Portuguese.swift"
expect_failure "comment check scans Swift interpolation comments" "Portuguese.swift:13:" \
    python3 Tools/check-comments.py "$FIXTURES/comments/Portuguese.swift"

# Every tracked shell script must start with a #! line: without one, zsh (the macOS
# default shell) runs it with sh and bash-only syntax breaks.
missing=$(git ls-files '*.sh' '*.zsh' | while IFS= read -r script; do
    [ "$(head -c 2 "$script")" = "#!" ] || echo "$script"
done)
if [ -z "$missing" ]; then
    echo "✅ every shell script has a shebang"
else
    echo "❌ every shell script has a shebang (missing: $missing)"
    failures=$((failures + 1))
fi

echo
if [ "$failures" -eq 0 ]; then echo "All tool tests passed"; else echo "$failures tool test(s) failed"; fi
exit $(( failures > 0 ))
