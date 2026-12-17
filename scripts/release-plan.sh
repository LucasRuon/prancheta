#!/bin/bash
# Decide whether a commit needs a new GitHub release.
# Usage:
#   scripts/release-plan.sh <ref>            push to main: publish=true when the version has no tag yet
#   scripts/release-plan.sh <ref> <base>     pull request: fail when the DMG changes but the version
#                                            already has a release (RELEASE_PLAN_NO_RELEASE=1, set by
#                                            the "no-release" label, turns the failure into a warning)
# Prints key=value lines (version, tag, publish) and appends them to $GITHUB_OUTPUT when set.
set -euo pipefail
cd "$(dirname "$0")/.."

# Paths whose changes alter the published DMG.
APP_PATHS=(Prancheta Prancheta.xcodeproj scripts/build-dmg.sh scripts/dmg Tools/make-dmg-background.swift)

fail() { echo "::error::$*" >&2; exit 1; }
emit() {
    echo "$1"
    if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "$1" >> "$GITHUB_OUTPUT"; fi
}
has_tag() { git rev-parse --verify --quiet "refs/tags/$1" >/dev/null; }
touches_app() { ! git diff --quiet "$1" "$2" -- "${APP_PATHS[@]}"; }

[ $# -ge 1 ] && [ $# -le 2 ] || fail "usage: scripts/release-plan.sh <ref> [<base>]"
head=$1
base=${2:-}

versions=$(git show "$head:Prancheta.xcodeproj/project.pbxproj" \
    | sed -n 's/.*MARKETING_VERSION = \([0-9][0-9.]*\);.*/\1/p' | sort -u)
[ -n "$versions" ] || fail "MARKETING_VERSION not found in the project."
[ "$(wc -l <<<"$versions")" -eq 1 ] || fail "Build configurations disagree on MARKETING_VERSION: $(tr '\n' ' ' <<<"$versions")"
version=$versions
tag="v$version"
emit "version=$version"
emit "tag=$tag"

if [ -n "$base" ]; then
    merge_base=$(git merge-base "$base" "$head")
    if touches_app "$merge_base" "$head" && has_tag "$tag"; then
        message="This change alters the DMG, but version $version already has release $tag."
        if [ "${RELEASE_PLAN_NO_RELEASE:-}" = 1 ]; then
            echo "::warning::$message Allowed by the no-release label."
        else
            fail "$message Raise MARKETING_VERSION and CURRENT_PROJECT_VERSION in this pull request, or add the no-release label when the DMG content does not change."
        fi
    fi
    emit "publish=false"
elif has_tag "$tag"; then
    # Pull requests enforce the bump; here it is only a reminder (e.g. after a no-release label).
    if touches_app "$tag" "$head"; then
        echo "::warning::App files changed after $tag without a new version; nothing is published."
    fi
    emit "publish=false"
else
    emit "publish=true"
fi
