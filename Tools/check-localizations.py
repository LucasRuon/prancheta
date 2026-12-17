#!/usr/bin/env python3
"""Checks that every String Catalog key has a Portuguese translation.

English is the source language (the keys); the Brazilian Portuguese text is the
translation, shipped as the `pt` localization (AD-006). A key fails when its
`pt` value is missing, empty or not `translated`, when it is marked `stale`, or
when the `pt` value does not carry the same placeholders (`%@`, `%lld`,
`${name}`) as the key, in the same order unless they are numbered (`%2$@`).
A plural `zero`, `one` or `two` form may leave out a number ("Um item").
Keys marked "Don't translate" are skipped.

Usage: python3 Tools/check-localizations.py [catalog.xcstrings ...]
       (default: every .xcstrings under Prancheta/: Localizable, ServicesMenu,
       AppShortcuts and InfoPlist when present)
Exit 0 when all keys are translated; exit 1 naming each failing key.
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TRANSLATION = "pt"  # Brazilian Portuguese text, shipped as `pt` (AD-006)
FORMAT = re.compile(r"%(?:(\d+)\$)?[-+ #0']*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j)?([@dDiuUxXoOfFeEgGcCsSpaA])")
NAMED = re.compile(r"\$\{[A-Za-z_][A-Za-z0-9_]*\}")


# Plural forms that may name the count in words instead of printing it.
WORDED_PLURALS = {"zero", "one", "two"}


def placeholders(text):
    """The format arguments of a string as sorted (position, kind) pairs, and
    its `${name}` placeholders. An unnumbered placeholder takes the next
    position, so a swapped order differs; `%n$` sets the position. `%%` is
    not a placeholder."""
    text = text.replace("%%", "")
    arguments, following = [], 1
    for match in FORMAT.finditer(text):
        if match.group(1):
            position = int(match.group(1))
        else:
            position, following = following, following + 1
        arguments.append((position, match.group(2).lower().replace("i", "d")))
    return sorted(arguments), sorted(NAMED.findall(text))


def same_placeholders(value, key, plural_form):
    """The value formats the key's arguments; a worded plural form may leave
    out integer arguments (the count), but nothing else."""
    (arguments, named), (expected, expected_named) = placeholders(value), placeholders(key)
    if (arguments, named) == (expected, expected_named):
        return True
    if plural_form not in WORDED_PLURALS or named != expected_named:
        return False
    return set(arguments) <= set(expected) and all(kind == "d" for _, kind in set(expected) - set(arguments))


def units(localization, plural_form=None):
    """Every stringUnit / stringSet under a localization, including variations,
    with the plural form it belongs to (None outside a plural variation)."""
    if not isinstance(localization, dict):
        return
    for name in ("stringUnit", "stringSet"):
        if name in localization:
            yield localization[name], plural_form
    for kind, variation in localization.get("variations", {}).items():
        for case, content in variation.items():
            yield from units(content, case if kind == "plural" else plural_form)
    for substitution in localization.get("substitutions", {}).values():
        yield from units(substitution, plural_form)


def check(path):
    with open(path, encoding="utf-8") as handle:
        catalog = json.load(handle)
    name = os.path.basename(path)
    problems = []
    if catalog.get("sourceLanguage") != "en":
        problems.append(f"{name}: source language is {catalog.get('sourceLanguage')!r}, expected 'en'")
    for key, entry in catalog.get("strings", {}).items():
        if entry.get("shouldTranslate") is False:
            continue
        if entry.get("extractionState") == "stale":
            problems.append(f"{name}: {key!r}: stale (no longer in the code)")
            continue
        found = list(units(entry.get("localizations", {}).get(TRANSLATION)))
        if not found:
            problems.append(f"{name}: {key!r}: missing {TRANSLATION}")
            continue
        for unit, plural_form in found:
            values = unit.get("values") if "values" in unit else [unit.get("value", "")]
            if unit.get("state") != "translated" or not all(values):
                problems.append(f"{name}: {key!r}: {TRANSLATION} is {unit.get('state', 'empty')!r}, not translated")
            elif "values" not in unit and not same_placeholders(values[0], key, plural_form):
                problems.append(f"{name}: {key!r}: {TRANSLATION} placeholders differ from the key")
    return len(catalog.get("strings", {})), problems


def main(argv):
    paths = argv[1:] or sorted(glob.glob(os.path.join(ROOT, "Prancheta", "**", "*.xcstrings"), recursive=True))
    if not paths:
        print("❌ no .xcstrings catalog found")
        return 1
    total, problems = 0, []
    for path in paths:
        count, found = check(path)
        total += count
        problems += found
    for problem in problems:
        print(f"❌ {problem}")
    if problems:
        print(f"\n{len(problems)} key(s) without a usable {TRANSLATION} translation")
        return 1
    print(f"✅ {total} keys translated to {TRANSLATION} in {len(paths)} catalogs")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
