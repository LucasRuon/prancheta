#!/bin/bash
# Checks the GitHub repository metadata: description, homepage and topics.
# Needs the gh CLI, signed in. Read-only: it never changes the repository settings.
# Usage: bash Tests/repo-metadata.sh
set -u

REPO="LucasRuon/prancheta"
WANT_DESCRIPTION="Clipboard manager for macOS: history, search inside screenshots, privacy and pinboards. Swift + SwiftUI."
WANT_HOMEPAGE="https://lucasruon.github.io/prancheta/"
WANT_TOPICS="clipboard
clipboard-manager
macos
menu-bar-app
swift
swiftui"

if ! command -v gh >/dev/null 2>&1; then
  echo "❌ gh CLI not found"
  exit 1
fi

JSON=$(gh repo view "$REPO" --json description,homepageUrl,repositoryTopics 2>&1) || {
  echo "❌ could not read $REPO: $JSON"
  exit 1
}

# Pull the three fields out of the JSON with python3 (always present on macOS).
field() {
  printf '%s' "$JSON" | python3 -c '
import json, sys
data = json.load(sys.stdin)
name = sys.argv[1]
if name == "topics":
    topics = data.get("repositoryTopics") or []
    print("\n".join(sorted(t["name"] for t in topics)))
else:
    print(data.get(name) or "")
' "$1"
}

failed=0
compare() {  # label, wanted, actual
  if [ "$2" = "$3" ]; then
    echo "✅ $1"
  else
    echo "❌ $1"
    echo "   expected: $2"
    echo "   actual:   $3"
    failed=1
  fi
}

compare "repo description" "$WANT_DESCRIPTION" "$(field description)"
compare "repo homepage" "$WANT_HOMEPAGE" "$(field homepageUrl)"
compare "repo topics" "$(printf '%s\n' "$WANT_TOPICS" | sort)" "$(field topics)"

exit $failed
