#!/bin/zsh
# Checks the history shelf's open and close animations on the real screen
# (feature shelf-open-animation, AD-007).
#
# Uses the Debug app (built here if missing) on an isolated demo history
# (Tools/demo-history.py): 20 fresh launches of `Prancheta --test-shelf-animation first-open`,
# then `Prancheta --test-shelf-animation`, which opens and closes the real shelf and
# reads every frame, then `Prancheta --medir-desempenho`.
# Prints one ✅/❌ line per assertion; exits 1 if any fails.
#
# Needs a logged-in graphical session and the login keychain: the demo store gets
# its own test key ("chave-teste-…"), deleted at the end. Never pastes and never
# touches the clipboard; while it runs, the shelf opens and closes on screen.
set -u
cd "${0:A:h}/.."
ROOT=$PWD
APP=$ROOT/build.noindex/debug/Build/Products/Debug/Prancheta.app
BIN=$APP/Contents/MacOS/Prancheta
WORK=$ROOT/build.noindex/shelf-animation
STORE=$WORK/store
SERVICE=com.lucasruon.Prancheta.historico
FAILED=0

if [[ ! -x $BIN ]]; then
    print "Building the Debug app…"
    xcodebuild -project Prancheta.xcodeproj -scheme Prancheta -configuration Debug \
        -derivedDataPath build.noindex/debug -destination 'generic/platform=macOS' \
        CODE_SIGN_IDENTITY=- build -quiet || { print "❌ Debug build failed"; exit 1 }
fi

# The Keychain account the app uses for a test store (see HistoryKey.account).
account() { print -n "chave-teste-$(print -n "$1" | shasum -a 256 | cut -c1-16)" }
forget_key() { security delete-generic-password -s $SERVICE -a "$(account $1)" >/dev/null 2>&1 }

# run_app <arguments…>: runs the app on the demo store, killing it after 300 s.
run_app() {
    PRANCHETA_STORE_DIR=$STORE $BIN "$@" -AppleLanguages "(en)" &
    local pid=$!
    { sleep 300; kill $pid 2>/dev/null } &!
    local watchdog=$!
    wait $pid
    local code=$?
    kill $watchdog 2>/dev/null
    return $code
}

report() { # report <ok 0|1> <label> [detail]
    if [[ $1 == 0 ]]; then
        print "✅ $2"
    else
        FAILED=1
        print "❌ $2${3:+  ($3)}"
    fi
}

rm -rf $WORK
mkdir -p $WORK
forget_key $STORE
python3 Tools/demo-history.py $WORK/demo.zip Tools/icon-1024.png Tools/icon-1024.png --lang en >/dev/null
run_app --importar $WORK/demo.zip >/dev/null 2>&1 || print "❌ demo import failed"

# C4: the first open of a fresh process, 20 launches.
passed=0
for run in {1..20}; do
    line=$(run_app --test-shelf-animation first-open 2>/dev/null | grep '^first-open:')
    [[ $line == "first-open: pass"* ]] && (( passed++ ))
    [[ $line == "first-open: pass"* ]] || print "   launch $run: ${line:-no result}"
done
report $(( passed != 20 )) "first launch open: 20 of 20 animate" "$passed of 20"

# The probe: every other assertion that needs the running shelf.
probe=$(run_app --test-shelf-animation 2>/dev/null)
probe_code=$?
# C18 also needs the shipped default to be the system setting, not a copy of its value.
if ! grep -q 'var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }' \
        Prancheta/Shelf/PanelController.swift; then
    probe=${probe//"✅ default reduce motion source is system"/"❌ default reduce motion source is system  (default is not NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)"}
fi
print -r -- "$probe" | grep -E '^(✅|❌) '
if (( probe_code != 0 )) || print -r -- "$probe" | grep -q '^❌ ' || ! print -r -- "$probe" | grep -q '^✅ '; then
    FAILED=1
    (( probe_code != 0 )) && ! print -r -- "$probe" | grep -q '^❌ ' && print "❌ animation probe exited $probe_code"
fi

# C12: the paste paths and the Stack menu item still close the shelf without animation.
# (Running them would paste or open the Stack, so the source is checked.)
python3 - <<'PYTHON'
import re, sys
panel = open("Prancheta/Shelf/PanelController.swift", encoding="utf-8").read()
shelf = open("Prancheta/Shelf/ShelfView.swift", encoding="utf-8").read()

def body(source, signature):
    start = source.find(signature)
    if start < 0:
        return ""
    depth, i = 0, source.index("{", start)
    for j in range(i, len(source)):
        depth += {"{": 1, "}": -1}.get(source[j], 0)
        if depth == 0:
            return source[i:j + 1]
    return ""

paths = [body(panel, "func paste(_ item: ClipItem"), body(panel, "func pasteSelection("),
         body(panel, "func pasteCleanLink(")]
# Each path hides without animation before sending ⌘V to the app in front.
paste_ok = all(re.search(r"hide\(animated: false\)[\s\S]*sendPasteShortcut", path) for path in paths)
print(("✅ " if paste_ok else "❌ ") + "paste path closes without animation"
      + ("" if paste_ok else "  (a paste path does not call hide(animated: false) before ⌘V)"))
stack = re.search(r'"Open Stack"\)\)\s*\{\s*controller\.hide\(animated: false\)\s*StackController\.shared\.toggle\(\)', shelf)
print(("✅ " if stack else "❌ ") + "Stack path closes without animation"
      + ("" if stack else "  (the Stack menu item does not call hide(animated: false) first)"))
sys.exit(0 if paste_ok and stack else 1)
PYTHON
(( $? != 0 )) && FAILED=1

# C17: the performance mode still runs and scrolls the real shelf.
bench=$(run_app --medir-desempenho 2>&1)
bench_code=$?
expected='Scroll: wheel down (-300) → position 300  (expected 300)'
[[ $bench_code == 0 && $bench == *"$expected"* ]]
report $? "benchmark still runs and scrolls" "exit $bench_code; $(print -r -- $bench | grep 'wheel down' || print 'no scroll line')"

forget_key $STORE
exit $FAILED
