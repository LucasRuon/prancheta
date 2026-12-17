#!/bin/bash
# Go-live check for the product site: the page must answer exactly 200 (a redirect fails).
set -u
url=https://lucasruon.github.io/prancheta/
code=$(curl -sS -o /dev/null -w '%{http_code}' "$url")
if [ "$code" = 200 ]; then
    echo "✅ site answers 200 at $url"
else
    echo "❌ site answers $code at $url (expected 200)"
    exit 1
fi
