#!/usr/bin/env python3
"""Fails when a Swift string literal (outside comments) holds a Portuguese accented letter.

Interface text is written in English in the code and translated to pt-BR in the
String Catalog, so an accented literal in `Prancheta/**/*.swift` is almost always
Portuguese text that skipped the catalog.

Usage: python3 Tools/check-hardcoded-strings.py [file-or-folder ...]
       (default: Prancheta/)
Exit 0 when nothing is found; exit 1 listing file:line for each literal.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ACCENTS = set("áàâãéêíóôõúçÁÀÂÃÉÊÍÓÔÕÚÇ")

# Literals that must stay as they are, by file (relative to the repository root).
ALLOWED = {
    # SearchQuery filter aliases and suggestions: users type them in either
    # language whatever the interface language (AD-004).
    "Prancheta/Services/SearchQuery.swift": {"sensível", "mês"},
    # Keychain item label: stored on every installation and kept as is (C12).
    "Prancheta/Models/HistoryEncryption.swift": {"Prancheta: chave do histórico"},
}
# Every raw-string literal (`#"..."#`) in these files is a detection pattern, not text.
RAW_PATTERN_FILES = {"Prancheta/Services/SensitiveDetector.swift"}


def literals(source):
    """Yields (line, text, is_raw) for each string literal outside comments."""
    i, line, n = 0, 1, len(source)
    while i < n:
        c = source[i]
        if c == "\n":
            line += 1
            i += 1
        elif source.startswith("//", i):
            end = source.find("\n", i)
            i = n if end < 0 else end
        elif source.startswith("/*", i):
            depth, i = 1, i + 2
            while i < n and depth:
                if source.startswith("/*", i):
                    depth, i = depth + 1, i + 2
                elif source.startswith("*/", i):
                    depth, i = depth - 1, i + 2
                else:
                    line += source[i] == "\n"
                    i += 1
        elif c == '"' or (c == "#" and re.match(r'#+"', source[i:])):
            hashes = len(re.match(r"#*", source[i:]).group(0))
            i += hashes
            multi = source.startswith('"""', i)
            quote = '"""' if multi else '"'
            close = quote + "#" * hashes
            i += len(quote)
            start_line, start = line, i
            while i < n and not source.startswith(close, i):
                if source[i] == "\\" and hashes == 0:
                    if source.startswith("\\(", i):
                        i = skip_interpolation(source, i + 2)
                        continue
                    i += 2
                    continue
                if source[i] == "\n":
                    line += 1
                    if not multi:
                        break
                i += 1
            yield start_line, source[start:i], hashes > 0
            i += len(close)
        else:
            i += 1


def skip_interpolation(source, i):
    """Moves past `\\( ... )`, which may hold nested strings and parentheses."""
    depth = 1
    while i < len(source) and depth:
        if source[i] == "(":
            depth += 1
        elif source[i] == ")":
            depth -= 1
        elif source[i] == '"':
            j = i + 1
            while j < len(source) and source[j] != '"':
                j += 2 if source[j] == "\\" else 1
            i = j
        i += 1
    return i


def swift_files(paths):
    for path in paths:
        if os.path.isdir(path):
            for folder, _, names in os.walk(path):
                for name in sorted(names):
                    if name.endswith(".swift"):
                        yield os.path.join(folder, name)
        else:
            yield path


def main(argv):
    paths = argv[1:] or [os.path.join(ROOT, "Prancheta")]
    problems = 0
    for path in swift_files(paths):
        relative = os.path.relpath(os.path.abspath(path), ROOT)
        with open(path, encoding="utf-8") as handle:
            source = handle.read()
        for line, text, is_raw in literals(source):
            if not ACCENTS.intersection(text):
                continue
            if text in ALLOWED.get(relative, set()):
                continue
            if is_raw and relative in RAW_PATTERN_FILES:
                continue
            problems += 1
            print(f"❌ {relative}:{line}: \"{text.strip()[:80]}\"")
    if problems:
        print(f"\n{problems} hard-coded Portuguese literal(s): move the text to Localizable.xcstrings "
              "with an English key")
        return 1
    print("✅ no hard-coded Portuguese literals")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
