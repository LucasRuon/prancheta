#!/bin/bash
# Identifiers that installed copies depend on must not change (checks C12, C13):
# the Keychain item that holds the history key, the store folder, the App Intent
# type names that user shortcuts point to, and the OCR languages. Each line must
# be in the current file exactly as it was at 21c441d (before English first).
cd "$(dirname "$0")/.."
BASE=21c441d
failures=0

# same <label> <file> <exact line>
same() {
    local label=$1 file=$2 line=$3
    if ! git show "$BASE:$file" 2>/dev/null | grep -qF -- "$line"; then
        echo "❌ $label (not found at $BASE: $line)"; failures=$((failures + 1))
    elif ! grep -qF -- "$line" "$file"; then
        echo "❌ $label (changed in $file: $line)"; failures=$((failures + 1))
    else
        echo "✅ $label"
    fi
}

KEY=Prancheta/Models/HistoryEncryption.swift
same "Keychain service" $KEY 'private static let service = "com.lucasruon.Prancheta.historico"'
same "Keychain account" $KEY 'return "chave"'
same "Keychain test account" $KEY 'let digest = SHA256.hash(data: Data(Persistence.folder.standardizedFileURL.path.utf8))'
same "Keychain test account prefix" $KEY 'return "chave-teste-" + digest.prefix(8).map { String(format: "%02x", $0) }.joined()'
same "Keychain label" $KEY 'kSecAttrLabel as String: "Prancheta: chave do histórico",'
same "Keychain id file" $KEY 'private static var idFile: URL { Persistence.folder.appending(path: ".chave-id") }'

STORE=Prancheta/Models/Persistence.swift
same "store folder" $STORE 'return URL.applicationSupportDirectory.appending(path: "Prancheta", directoryHint: .isDirectory)'
same "store file" $STORE 'let configuration = ModelConfiguration(url: folder.appending(path: "Prancheta.store"))'

INTENTS=Prancheta/Intents/ClipIntents.swift
for intent in RecentClipsIntent SearchClipsIntent CopyClipIntent SaveTextIntent OpenShelfIntent; do
    same "intent type $intent" $INTENTS "struct $intent: AppIntent {"
done

same "OCR languages pt-BR and en-US" Prancheta/Services/OCRService.swift \
    'request.recognitionLanguages = ["pt-BR", "en-US"]'

echo
if [ "$failures" -eq 0 ]; then echo "Stable identifiers unchanged"; else echo "$failures stable identifier(s) changed"; fi
exit $(( failures > 0 ))
