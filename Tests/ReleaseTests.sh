#!/bin/bash
# Exercise the release plan and the release notes in a temporary repository, without network.
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
failures=0

check() { # check <label> <command...>
    local label=$1
    shift
    if "$@" >/dev/null 2>&1; then echo "✅ release: $label"; else echo "❌ release: $label"; failures=$((failures + 1)); fi
}
fails() { ! "$@"; }

repo="$root/repo"
mkdir -p "$repo/scripts" "$repo/Prancheta.xcodeproj" "$repo/Prancheta" "$repo/docs"
cp scripts/release-plan.sh "$repo/scripts/"
git -C "$repo" init -q -b main
git -C "$repo" config user.name test
git -C "$repo" config user.email test@example.invalid
set_version() {
    printf 'MARKETING_VERSION = %s;\nMARKETING_VERSION = %s;\n' "$1" "${2:-$1}" > "$repo/Prancheta.xcodeproj/project.pbxproj"
}
commit() { git -C "$repo" add -A && git -C "$repo" commit -qm "$1"; }
plan() { "$repo/scripts/release-plan.sh" "$@"; }

set_version 1.0
echo app > "$repo/Prancheta/App.swift"
commit "first"
check "new version publishes" grep -qx "publish=true" <(plan HEAD)
check "plan prints the tag" grep -qx "tag=v1.0" <(plan HEAD)

git -C "$repo" tag v1.0
check "released version does not publish again" grep -qx "publish=false" <(plan HEAD)

echo site > "$repo/docs/index.html"
commit "docs only"
check "docs change after release passes" grep -qx "publish=false" <(plan HEAD)

git -C "$repo" switch -qc feature
echo changed > "$repo/Prancheta/App.swift"
commit "app change"
check "pull request changing the app without a bump fails" fails plan HEAD main
check "no-release label lets the pull request pass" env RELEASE_PLAN_NO_RELEASE=1 "$repo/scripts/release-plan.sh" HEAD main
check "pull request failure explains the bump" grep -qF "Raise MARKETING_VERSION" <(plan HEAD main 2>&1 || true)
check "push changing the app without a bump only warns" grep -qx "publish=false" <(plan HEAD)
check "push without a bump prints the warning" grep -qF "::warning::App files changed after v1.0" <(plan HEAD)
set_version 1.1
commit "bump"
check "pull request with a bump passes" grep -qx "publish=false" <(plan HEAD main)
check "push with a bump publishes" grep -qx "publish=true" <(plan HEAD)

set_version 1.2 1.3
commit "mismatch"
check "configurations with different versions fail" fails plan HEAD

GITHUB_OUTPUT="$root/output" plan HEAD~1 >/dev/null
check "outputs go to GITHUB_OUTPUT" grep -qx "version=1.1" "$root/output"

notes=$(python3 -I - "$here/scripts/release-notes.py" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("notes", sys.argv[1])
notes = importlib.util.module_from_spec(spec)
spec.loader.exec_module(notes)
body = ("## Goal\nx\n\n## Release notes\n- Faster search\n- Fix (#7)\n\n### Portuguese\n- Busca mais rápida\n\n"
        "## Verification\n- tests\n")
pulls = [{"number": 7, "title": "Search", "body": body},
         {"number": 8, "title": "Docs only", "body": "## Goal\nREADME"}]
print(notes.compose("o/r", "v1.2", "abc", "v1.1", pulls))
print("SUBJECTS", notes.PR_SUBJECT.search("Merge pull request #12 from o/b").group(1),
      notes.PR_SUBJECT.search("Fix it (#13)").group(2))
print("FALLBACK", "- Docs only (#8)" in notes.compose("o/r", "v1.2", "abc", None, pulls[1:]))
PY
)
check "notes take the English bullets with the pull request number" grep -qxF -- "- Faster search (#7)" <<<"$notes"
check "notes do not repeat a cited number" grep -qxF -- "- Fix (#7)" <<<"$notes"
check "notes carry the Portuguese bullets" grep -qxF -- "- Busca mais rápida (#7)" <<<"$notes"
check "notes stop at the next section" fails grep -qF "tests" <<<"$notes"
check "notes skip pull requests without release notes" fails grep -qF "Docs only" <<<"$notes"
check "notes link the DMG of the tag" grep -qF "releases/download/v1.2/Prancheta-1.2.dmg" <<<"$notes"
check "notes carry the hash" grep -qF 'SHA-256: `abc`' <<<"$notes"
check "notes read merge and squash subjects" grep -qx "SUBJECTS 12 13" <<<"$notes"
check "notes fall back to titles" grep -qx "FALLBACK True" <<<"$notes"

[ "$failures" -eq 0 ]
