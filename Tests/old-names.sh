#!/bin/bash
# Reject obsolete door 3 names anywhere tracked, and require every replacement.
set -euo pipefail
cd "$(dirname "$0")/.."

# Assemble legacy spellings so this check does not match its own source.
legacy=("gerar""-dmg" "criar""-certificado" "demo""-historico"
        "gerar""-historico-teste" "paste""-ajudante" "paste""-para-prancheta"
        "RESULT""ADOS" "docs/""imagens" "gerar""-icone")
pattern=$(IFS='|'; echo "${legacy[*]}")
failed=0
if found=$(git grep -nE "$pattern" 2>&1); then
    echo "$found"
    failed=1
else
    status=$?
    if [ "$status" -ne 1 ]; then
        echo "git grep failed (exit $status): $found" >&2
        failed=1
    fi
fi
for path in scripts/build-dmg.sh scripts/create-certificate.sh \
    Tools/demo-history.py Tools/generate-test-history.py Tools/paste-helper.swift \
    Tools/paste-to-prancheta.py Tools/LinkPreview/RESULTS.md scripts/generate-icon.swift install.sh; do
    if [ ! -f "$path" ]; then echo "Missing door 3 file: $path"; failed=1; fi
done
if [ ! -d docs/images ]; then echo "Missing door 3 directory: docs/images"; failed=1; fi
if [ "$failed" -eq 0 ]; then echo "All door 3 paths exist; no old names found"; fi
exit "$failed"
