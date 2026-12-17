#!/usr/bin/env python3
"""Write the notes of a Prancheta release from the pull requests merged since the last tag.

Usage: python3 scripts/release-notes.py --tag v1.7 --sha256 <hash> [--repo owner/name] [--head REF]

Each pull request may carry a "## Release notes" section: English bullets first and,
optionally, a "### Portuguese" subsection with the same bullets in Portuguese.
Pull requests without that section stay out of the notes (docs, tests, tooling).
When no pull request has the section, the notes list the pull request titles.
Reads pull requests with the gh CLI (GH_TOKEN in CI).
"""
import argparse
import json
import re
import subprocess
import sys

PR_SUBJECT = re.compile(r"^Merge pull request #(\d+)|\(#(\d+)\)$")
SECTION = re.compile(r"^##\s+Release notes\s*$", re.IGNORECASE)
PORTUGUESE = re.compile(r"^###\s+Portugu(?:ese|ês)", re.IGNORECASE)


def run(*args):
    return subprocess.run(args, check=True, capture_output=True, text=True).stdout.strip()


def previous_tag(head):
    try:
        return run("git", "describe", "--tags", "--abbrev=0", "--match", "v[0-9]*", f"{head}^")
    except subprocess.CalledProcessError:
        return None


def pull_numbers(previous, head):
    span = f"{previous}..{head}" if previous else head
    numbers = []
    for subject in run("git", "log", "--first-parent", "--format=%s", span).splitlines():
        match = PR_SUBJECT.search(subject)
        if match:
            numbers.append(int(match.group(1) or match.group(2)))
    return sorted(set(numbers))


def release_section(body):
    """Return (english, portuguese) lines of the "## Release notes" section."""
    english, portuguese, current = [], [], None
    for line in (body or "").replace("\r\n", "\n").splitlines():
        if SECTION.match(line):
            current = english
        elif current is not None and re.match(r"^##\s", line):
            break
        elif current is not None and PORTUGUESE.match(line):
            current = portuguese
        elif current is not None:
            current.append(line)
    return trim(english), trim(portuguese)


def trim(lines):
    while lines and not lines[0].strip():
        lines.pop(0)
    while lines and not lines[-1].strip():
        lines.pop()
    return lines


def cite(lines, number):
    """Append (#N) to top-level bullets that do not mention the pull request yet."""
    return [f"{line} (#{number})" if line.startswith("- ") and f"#{number}" not in line else line
            for line in lines]


def compose(repo, tag, sha256, previous, pulls):
    version = tag.lstrip("v")
    english, portuguese, titles = [], [], []
    for pull in pulls:
        en, pt = release_section(pull["body"])
        english += cite(en, pull["number"])
        portuguese += cite(pt, pull["number"])
        titles.append(f"- {pull['title']} (#{pull['number']})")
    english = english or titles or ["- Maintenance release."]

    install = f"curl -fsSL https://raw.githubusercontent.com/{repo}/main/install.sh | bash"
    parts = [
        f"**[Download Prancheta {version}](https://github.com/{repo}/releases/download/{tag}/"
        f"Prancheta-{version}.dmg)** · macOS 14 or later · Apple Silicon and Intel",
        "Recommended: install from the Terminal, which avoids the Gatekeeper warning on first launch:",
        f"```\n{install}\n```",
        "## What's new\n" + "\n".join(english),
        "## How to update\nQuit Prancheta and run the Terminal command above, or open the DMG and "
        "drag the app to Applications, choosing Replace.",
    ]
    if portuguese:
        parts += [
            "---",
            "## Novidades (pt-BR)\n" + "\n".join(portuguese),
            "**Como atualizar:** saia da Prancheta e rode o comando do Terminal acima, ou abra o DMG "
            "e arraste o app para Aplicativos, escolhendo Substituir.",
        ]
    parts.append(f"SHA-256: `{sha256}`")
    if previous:
        parts.append(f"**Full changelog:** https://github.com/{repo}/compare/{previous}...{tag}")
    return "\n\n".join(parts) + "\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", required=True)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--repo", default="LucasRuon/prancheta")
    parser.add_argument("--head", default="HEAD")
    args = parser.parse_args()

    previous = previous_tag(args.head)
    pulls = [json.loads(run("gh", "pr", "view", str(number), "--repo", args.repo,
                            "--json", "number,title,body"))
             for number in pull_numbers(previous, args.head)]
    sys.stdout.write(compose(args.repo, args.tag, args.sha256, previous, pulls))


if __name__ == "__main__":
    main()
