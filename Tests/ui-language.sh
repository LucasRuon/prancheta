#!/bin/zsh
# Renders the interface in English and in Brazilian Portuguese and reads it back with OCR.
# The Portuguese text ships as the `pt` localization (pt.lproj, AD-006); the app is
# launched with -AppleLanguages "(pt-BR)", which macOS resolves to it.
#
# Uses the Debug app (built here if missing), fills a demo history per language
# (Tools/demo-historico.py), runs `Prancheta --capturar-telas` with
# -AppleLanguages "(en)" and "(pt-BR)", reads each capture with Vision
# (Tools/ocr-text.swift) and checks the compiled .strings in the app bundle.
# Prints one ✅/❌ line per assertion; exits 1 if any fails.
#
# Needs a logged-in graphical session and the login keychain: each demo store
# gets its own test key ("chave-teste-…"), deleted at the end.
set -u
cd "${0:A:h}/.."
ROOT=$PWD
APP=$ROOT/build.noindex/debug/Build/Products/Debug/Prancheta.app
BIN=$APP/Contents/MacOS/Prancheta
WORK=$ROOT/build.noindex/ui-language
SERVICE=com.lucasruon.Prancheta.historico

if [[ ! -x $BIN ]]; then
    print "Building the Debug app…"
    xcodebuild -project Prancheta.xcodeproj -scheme Prancheta -configuration Debug \
        -derivedDataPath build.noindex/debug -destination 'generic/platform=macOS' \
        CODE_SIGN_IDENTITY=- build -quiet || { print "❌ Debug build failed"; exit 1 }
fi

# The Keychain account the app uses for a test store (see HistoryKey.account).
account() { print -n "chave-teste-$(print -n "$1" | shasum -a 256 | cut -c1-16)" }
forget_key() { security delete-generic-password -s $SERVICE -a "$(account $1)" >/dev/null 2>&1 }

# run_app <store> <language> <arguments…>: runs the app, killing it after 180 s.
run_app() {
    local store=$1 language=$2
    shift 2
    PRANCHETA_STORE_DIR=$store $BIN "$@" -AppleLanguages "($language)" &
    local pid=$!
    { sleep 180; kill $pid 2>/dev/null } &!
    local watchdog=$!
    wait $pid
    local code=$?
    kill $watchdog 2>/dev/null
    return $code
}

rm -rf $WORK
mkdir -p $WORK
xcrun swiftc -O Tools/ocr-text.swift -o $WORK/ocr-text || { print "❌ OCR tool did not build"; exit 1 }

# format-count <app> <localization> <key> <argument…>: formats a key from the app's
# compiled strings (plural rules included); a numeric argument is passed as an integer.
cat > $WORK/format-count.swift <<'SWIFT'
import Foundation
let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 3, let bundle = Bundle(path: arguments[0]) else { exit(2) }
let format = bundle.localizedString(forKey: arguments[2], value: nil, table: "Localizable",
                                    localizations: [Locale.Language(identifier: arguments[1])])
let values: [CVarArg] = arguments.dropFirst(3).map { Int($0).map { $0 as CVarArg } ?? $0 as CVarArg }
print(String(format: format, locale: Locale(identifier: arguments[1]), arguments: values))
SWIFT
xcrun swiftc -O $WORK/format-count.swift -o $WORK/format-count || { print "❌ format tool did not build"; exit 1 }

for language in en pt-BR; do
    store=$WORK/store-$language
    forget_key $store
    python3 Tools/demo-historico.py $WORK/demo-$language.zip Tools/icon-1024.png Tools/icon-1024.png \
        --lang $language >/dev/null
    run_app $store $language --importar $WORK/demo-$language.zip >/dev/null 2>&1 \
        || print "❌ $language: demo import failed"
    run_app $store $language --capturar-telas $WORK/shots-$language >/dev/null 2>&1 \
        || print "❌ $language: capture failed"
    forget_key $store
    $WORK/ocr-text $WORK/shots-$language/*.png > $WORK/ocr-$language.txt 2>/dev/null
done

python3 - "$ROOT" "$APP" "$WORK" <<'PYTHON'
import json, os, plistlib, re, subprocess, sys

root, app, work = sys.argv[1:4]
# The compiled localization holding each interface language.
LPROJ = {"en": "en", "pt-BR": "pt"}
resources = os.path.join(app, "Contents", "Resources")
failures = 0

def report(ok, label, detail=""):
    global failures
    failures += not ok
    print(("✅ " if ok else "❌ ") + label + ("" if ok or not detail else f"  ({detail})"))

def strings(language, table):
    path = os.path.join(resources, f"{language}.lproj", f"{table}.strings")
    if not os.path.exists(path):
        return {}
    # Compiled .strings may be binary or UTF-16 text; plutil reads every form.
    output = subprocess.run(["plutil", "-convert", "json", "-o", "-", path], capture_output=True, check=True)
    return json.loads(output.stdout)

# C2: exactly en and pt (door 5), and English as the development region.
lprojs = sorted(name for name in os.listdir(resources) if name.endswith(".lproj"))
report(lprojs == ["en.lproj", "pt.lproj"], "app ships en and pt only", ", ".join(lprojs))
pbxproj = open(os.path.join(root, "Prancheta.xcodeproj", "project.pbxproj"), encoding="utf-8").read()
region = re.search(r"developmentRegion = ([^;]+);", pbxproj)
report(region is not None and region.group(1).strip('"') == "en", "developmentRegion is en",
       region.group(1) if region else "missing")

# Words that only show up in Portuguese text, and words that only show up in English text.
PORTUGUESE = {
    "não", "nao", "você", "voce", "itens", "histórico", "historico", "configurações", "busca",
    "buscar", "colar", "cola", "copiar", "apagar", "limpar", "pilha", "favoritos", "quadro",
    "imagem", "imagens", "arquivo", "arquivos", "texto", "atalho", "atalhos", "ativar", "mostrar",
    "manter", "agora", "hoje", "ontem", "semana", "mês", "privacidade", "geral", "senha", "senhas",
    "cartões", "sensíveis", "dados", "dicas", "continuar", "começar", "permitir", "abrir", "sair",
    "versão", "notas", "segundos", "minutos", "caracteres", "área", "transferência", "boas",
    "vindas", "para", "sem", "dos", "das", "uma", "que", "de", "da", "em", "há",
}
ENGLISH = {
    "the", "and", "settings", "search", "clipboard", "history", "favorites", "paste", "delete",
    "clear", "stack", "welcome", "tips", "privacy", "general", "shortcuts", "sensitive",
    "passwords", "today", "yesterday", "week", "month", "minutes", "ago", "now", "open", "quit",
    "keep", "storage", "you", "your", "with", "items", "allow", "characters", "files", "next",
    "hover", "show", "erase", "type", "date",
}
ACCENTS = set("ãõçáéíóúâêôÃÕÇÁÉÍÓÚÂÊÔ")
# (name, verb, capture files)
SCREENS = [
    ("shelf", "is", ["shelf.png"]),
    ("welcome pages", "are", ["welcome-1.png", "welcome-2.png"]),
    ("settings general", "is", ["settings-general.png"]),
    ("settings privacy", "is", ["privacy.png"]),
    ("settings shortcuts", "is", ["shortcuts.png"]),
    ("stack", "is", ["stack.png"]),
]

def ocr(language):
    """Recognized text per capture file name."""
    texts, current = {}, None
    path = os.path.join(work, f"ocr-{language}.txt")
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            line = line.rstrip("\n")
            if line.startswith("== "):
                current = os.path.basename(line[3:])
                texts[current] = []
            elif current:
                texts[current].append(line)
    return texts

def words(text):
    return [word.lower() for word in re.findall(r"[A-Za-zÀ-ÿ]+", text)]

def screen_text(texts, files):
    missing = [name for name in files if not texts.get(name)]
    return "\n".join("\n".join(texts.get(name, [])) for name in files), missing

# C3: the English captures hold no Portuguese marker word and no Portuguese accent.
english = ocr("en")
for screen, verb, files in SCREENS:
    text, missing = screen_text(english, files)
    found = sorted({word for word in words(text) if word in PORTUGUESE} | (ACCENTS & set(text)))
    ok = not missing and not found
    report(ok, f"en: {screen} {'has' if verb == 'is' else 'have'} no Portuguese",
           f"no text read from {', '.join(missing)}" if missing else "found: " + ", ".join(found))

# C4: the Services menu item.
info = plistlib.load(open(os.path.join(app, "Contents", "Info.plist"), "rb"))
services_key = info.get("NSServices", [{}])[0].get("NSMenuItem", {}).get("default")
for language, expected in [("en", "Save to Prancheta"), ("pt-BR", "Salvar na Prancheta")]:
    got = strings(LPROJ[language], "ServicesMenu").get(services_key or "")
    report(services_key == "Save to Prancheta" and got == expected,
           f"{language}: Services item is {expected}", f"key {services_key!r} → {got!r}")

# C5: App Shortcuts titles (compiled metadata keys and en.lproj values) and Siri phrases.
titles = {
    "RecentClipsIntent": "Get Recent Prancheta Items",
    "SearchClipsIntent": "Search Prancheta",
    "CopyClipIntent": "Copy Prancheta Item",
    "SaveTextIntent": "Save Text to Prancheta",
    "OpenShelfIntent": "Open Prancheta History",
}
metadata = json.load(open(os.path.join(resources, "Metadata.appintents", "extract.actionsdata")))
english_strings, portuguese_strings = strings("en", "Localizable"), strings("pt", "Localizable")
wrong = []
for intent, title in titles.items():
    key = metadata["actions"].get(intent, {}).get("title", {}).get("key")
    translated = portuguese_strings.get(key, title)
    if key != title or english_strings.get(key) != title or translated == title:
        wrong.append(f"{intent}: key {key!r}, en {english_strings.get(key)!r}, pt-BR {translated!r}")
report(not wrong, "en: 5 App Shortcuts titles are English", "; ".join(wrong))

english_phrases, portuguese_phrases = strings("en", "AppShortcuts"), strings("pt", "AppShortcuts")
untranslated = [key for key in english_phrases
                if not portuguese_phrases.get(key) or portuguese_phrases[key] == english_phrases[key]]
ok = (len(english_phrases) >= 4 and set(english_phrases) == set(portuguese_phrases) and not untranslated
      and all("${applicationName}" in value for value in list(english_phrases.values()) + list(portuguese_phrases.values())))
report(ok, "en and pt-BR: every Siri phrase translated",
       f"{len(english_phrases)} en, {len(portuguese_phrases)} pt-BR, untranslated: {untranslated}")

# C7: the pt-BR captures hold no English marker word and some Portuguese.
portuguese = ocr("pt-BR")
for screen, verb, files in SCREENS:
    text, missing = screen_text(portuguese, files)
    found = sorted({word for word in words(text) if word in ENGLISH})
    has_portuguese = any(word in PORTUGUESE for word in words(text))
    ok = not missing and not found and has_portuguese
    detail = (f"no text read from {', '.join(missing)}" if missing
              else "found: " + ", ".join(found) if found else "no Portuguese word")
    report(ok, f"pt-BR: {screen} {verb} Portuguese", detail)

# C11 (AD-005): the example target app name the captures use, as compiled.
renderer = open(os.path.join(root, "Prancheta", "Services", "ScreenshotRenderer.swift"), encoding="utf-8").read()
target = re.search(r'targetAppName = String\(localized: "([^"]+)"\)', renderer)
for language, expected in [("en", "Notes"), ("pt-BR", "Notas")]:
    got = strings(LPROJ[language], "Localizable").get(target.group(1)) if target else None
    report(got == expected, f"{language}: example target app is {expected}",
           f"key {target.group(1) if target else None!r} → {got!r}")

def formatted(language, key, *values):
    """A key formatted from the compiled strings of a language, as the app does."""
    output = subprocess.run([os.path.join(work, "format-count"), app, LPROJ[language], key,
                             *map(str, values)], capture_output=True, text=True)
    return output.stdout.rstrip("\n")

def all_read(cases, language):
    wrong = [f"{got!r} (expected {want!r})" for got, want in
             ((formatted(language, key, *values), want) for key, values, want in cases) if got != want]
    return not wrong, "; ".join(wrong)

# Counted messages read right with 1 (plural variations), and with 0 in Portuguese.
ok, detail = all_read([
    ("Imported %lld items.", [1], "Imported 1 item."),
    ("%lld were already in the history.", [1], "1 was already in the history."),
    ("%lld were left out for being older than the “Keep History” period.", [1],
     "1 was left out for being older than the “Keep History” period."),
    ("%lld with sensitive data were not saved (Privacy → Sensitive Data).", [1],
     "1 with sensitive data was not saved (Privacy → Sensitive Data)."),
    ("%lld sensitive items were left out.", [1], "1 sensitive item was left out."),
    ("Exported %lld items (%@) to “%@”.", [1, "2 KB", "b.zip"], "Exported 1 item (2 KB) to “b.zip”."),
    ("You have %lld items (%@)", [1, "2 KB"], "You have 1 item (2 KB)"),
    ("%lld items deleted", [1], "1 item deleted"),
    ("%lld items in Favorites", [1], "1 item in Favorites"),
    ("%lld items pinned to “%@”", [1, "Work"], "1 item pinned to “Work”"),
    ("Imported %lld items.", [3], "Imported 3 items."),
    ("You have %lld items (%@)", [1500, "2 KB"], "You have 1,500 items (2 KB)"),
], "en")
report(ok, "en: counts of 1 read singular", detail)
ok, detail = all_read([
    ("Imported %lld items.", [1], "Importado 1 item."),
    ("%lld were already in the history.", [1], "1 já estava no histórico."),
    ("%lld were left out for being older than the “Keep History” period.", [1],
     "1 ficou de fora por ser mais antigo que o período de “Manter Histórico”."),
    ("%lld with sensitive data were not saved (Privacy → Sensitive Data).", [1],
     "1 com dados sensíveis não foi guardado (Privacidade → Dados Sensíveis)."),
    ("%lld sensitive items were left out.", [1], "1 item sensível ficou de fora."),
    ("Exported %lld items (%@) to “%@”.", [1, "2 KB", "b.zip"], "Exportado 1 item (2 KB) para “b.zip”."),
    ("You have %lld items (%@)", [1, "2 KB"], "Você tem 1 item (2 KB)"),
    ("%lld items deleted", [1], "1 item excluído"),
    ("%lld items in Favorites", [1], "1 item nos Favoritos"),
    ("%lld items pinned to “%@”", [1, "Work"], "1 item fixado em “Work”"),
    ("Imported %lld items.", [3], "Importados 3 itens."),
], "pt-BR")
report(ok, "pt-BR: counts of 1 read singular", detail)
ok, detail = all_read([
    ("Imported %lld items.", [0], "Importados 0 itens."),
    ("Exported %lld items (%@) to “%@”.", [0, "2 KB", "b.zip"], "Exportados 0 itens (2 KB) para “b.zip”."),
    ("You have %lld items (%@)", [0, "2 KB"], "Você tem 0 itens (2 KB)"),
], "pt-BR")
report(ok, "pt-BR: counts of 0 read plural", detail)

# The update alert names the installed version ("You have version 1.5.").
update = "You have version %@. Download the new .dmg from the release page and drag Prancheta to Applications, choosing Replace. Your history stays."
got = {language: formatted(language, update, "1.5") for language in LPROJ}
report(update in english_strings and got["en"] == update.replace("%@", "1.5")
       and got["pt-BR"].startswith("Você tem a versão 1.5. Baixe o novo .dmg"),
       "update alert says You have version 1.5", repr(got))

# The search field's help: Tab completes a key, Return uses a value.
helps = [value for key, value in english_strings.items() if key.startswith("Filters: app:slack")]
portuguese_helps = [portuguese_strings.get(key, "") for key in english_strings if key.startswith("Filters: app:slack")]
report(len(helps) == 1 and "Tab completes a key, ↩ uses a value." in helps[0]
       and "Tab completa a chave, ↩ usa o valor." in portuguese_helps[0],
       "search help: Tab completes, ↩ uses a value", repr(helps + portuguese_helps))

sys.exit(1 if failures else 0)
PYTHON
