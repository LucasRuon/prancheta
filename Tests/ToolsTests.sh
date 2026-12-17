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

echo
if [ "$failures" -eq 0 ]; then echo "All tool tests passed"; else echo "$failures tool test(s) failed"; fi
exit $(( failures > 0 ))
