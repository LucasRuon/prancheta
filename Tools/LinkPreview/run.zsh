#!/bin/zsh
# Compile the real shelf with a test entry point, without starting the installed app.
set -eu
cd "${0:A:h}/../.."
out=build.noindex/LinkPreview
app="$out/PranchetaPrevia.app"
mkdir -p "$out"
sources=()
for file in Prancheta/**/*.swift; do
    case ${file:t} in
        AppDelegate.swift|PranchetaApp.swift|HistoryEncryption.swift|Persistence.swift|Benchmark.swift) continue ;;
    esac
    sources+=("$file")
done
xcrun swiftc -swift-version 6 -default-isolation MainActor -parse-as-library -target "$(uname -m)-apple-macosx14.0" \
    -whole-module-optimization -num-threads 4 \
    $sources Tools/LinkPreview/*.swift -o "$out/PranchetaPrevia"
if [[ $# -gt 0 && $1 != --package ]]; then
    exec "$out/PranchetaPrevia" "$@"
fi
mkdir -p "$app/Contents/MacOS"
cp Tools/LinkPreview/Info.plist "$app/Contents/Info.plist"
cp "$out/PranchetaPrevia" "$app/Contents/MacOS/"
codesign --force --sign - "$app"
if [[ ${1:-} == --package ]]; then
    codesign --verify --strict "$app"
    exit 0
fi
exec "$app/Contents/MacOS/PranchetaPrevia"
