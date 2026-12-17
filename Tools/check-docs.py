#!/usr/bin/env python3
"""Checks the documentation and the product site.

Usage: python3 Tools/check-docs.py

Prints one line per assertion, "✅ <label>" or "❌ <label>", and exits 1 when any
assertion fails. Covers the two READMEs, the single-page site in docs/ and
CONTRIBUTING.md. Pure standard library; reads files only.
"""
import re
import sys
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE_URL = "https://lucasruon.github.io/prancheta/"
RELEASES_URL = "https://github.com/LucasRuon/prancheta/releases/latest"
REPO_URL = "https://github.com/LucasRuon/prancheta"
XATTR = "xattr -dr com.apple.quarantine /Applications/Prancheta.app"

failures = 0


def check(label: str, ok: bool) -> None:
    global failures
    print(("✅ " if ok else "❌ ") + label)
    if not ok:
        failures += 1


def read(relative: str) -> str:
    path = ROOT / relative
    return path.read_text(encoding="utf-8") if path.is_file() else ""


# ---------------------------------------------------------------- READMEs

readme_en = read("README.md")
readme_pt = read("README.pt-BR.md")


def first_line(text: str) -> str:
    return text.split("\n", 1)[0]


def headings(text: str, levels: str = "#{1,6}") -> list[str]:
    """Markdown headings outside fenced code blocks."""
    found, in_fence = [], False
    for line in text.split("\n"):
        if line.lstrip().startswith("```"):
            in_fence = not in_fence
        elif not in_fence:
            m = re.match(rf"^({levels})\s+(.*\S)\s*$", line)
            if m:
                found.append(m.group(2))
    return found


PORTUGUESE_ACCENTS = re.compile("[áàâãéêíóôõúç]", re.IGNORECASE)
PORTUGUESE_WORDS = re.compile(
    r"\b(para|com|do|da|dos|das|no|na|nos|nas|pelo|pela|uma|seu|sua|recursos|atalhos|"
    r"instalação|instalacao|privacidade|perguntas|frequentes|desenvolvedores|busca|"
    r"histórico|historico|por que|abertura|atualizando|existe|versão|versao)\b",
    re.IGNORECASE,
)


def is_english(heading: str) -> bool:
    return not PORTUGUESE_ACCENTS.search(heading) and not PORTUGUESE_WORDS.search(heading)


check("README.md first line links README.pt-BR.md", "README.pt-BR.md" in first_line(readme_en))
check("README.pt-BR.md first line links README.md", "README.md" in first_line(readme_pt))
check(
    "READMEs have the same section count",
    bool(readme_en) and len(headings(readme_en, "#{2,3}")) == len(headings(readme_pt, "#{2,3}")),
)
check(
    "README.md headings are English",
    bool(readme_en) and all(is_english(h) for h in headings(readme_en)),
)


def local_images(text: str) -> list[str]:
    sources = re.findall(r'<img\b[^>]*?\bsrc="([^"]+)"', text)
    sources += re.findall(r"!\[[^\]]*\]\(([^)\s]+)", text)
    return [s for s in sources if not re.match(r"^(https?:)?//", s)]


images_en, images_pt = local_images(readme_en), local_images(readme_pt)
check(
    "README.md images under docs/images/en",
    bool(images_en) and all(s.startswith("docs/images/en/") for s in images_en),
)
check(
    "README.pt-BR.md images under docs/images/pt-br",
    bool(images_pt) and all(s.startswith("docs/images/pt-br/") for s in images_pt),
)
check(
    "README images exist",
    bool(images_en + images_pt) and all((ROOT / s).is_file() for s in images_en + images_pt),
)

check(
    "READMEs have the first-open steps",
    XATTR in readme_en and XATTR in readme_pt
    and "Open Anyway" in readme_en and "Abrir Mesmo Assim" in readme_pt,
)


def answers_windows_linux(text: str, faq_heading: str) -> bool:
    """The FAQ section names Windows and Linux and says macOS 14 only."""
    if faq_heading not in headings(text, "#{2}"):
        return False
    faq = text.split(f"## {faq_heading}", 1)[1].split("\n## ", 1)[0]
    return "Windows" in faq and "Linux" in faq and "macOS 14" in faq


check(
    "READMEs answer Windows and Linux",
    answers_windows_linux(readme_en, "FAQ") and answers_windows_linux(readme_pt, "Perguntas frequentes"),
)
check("READMEs link the site", SITE_URL in readme_en and SITE_URL in readme_pt)

# ------------------------------------------------------------------- Site

SECTIONS = ["hero", "shelf", "download", "install", "features",
            "first-open", "privacy", "faq", "repository"]
VOID = {"img", "meta", "link", "br", "hr", "input", "source", "path", "circle", "rect", "ellipse"}


class SiteParser(HTMLParser):
    """Collects, per section id, the languages and facts found inside it."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.stack: list[tuple[str, str | None]] = []  # (tag, section id opened here)
        self.open_sections: list[str] = []
        self.langs: dict[str, set[str]] = {s: set() for s in SECTIONS}
        self.text: dict[str, str] = {s: "" for s in SECTIONS}
        self.hrefs: dict[str, list[str]] = {s: [] for s in SECTIONS}
        self.imgs: dict[str, set[str]] = {s: set() for s in SECTIONS}  # languages that have an <img>
        self.lang_stack: list[tuple[str, str]] = []
        self.external: list[str] = []
        self.styles: list[str] = []
        self.in_style = False

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        opened = None
        if a.get("id") in SECTIONS:
            opened = a["id"]
            self.open_sections.append(opened)
        lang = a.get("data-lang")
        if tag not in VOID:
            self.stack.append((tag, opened))
            if lang:
                self.lang_stack.append((tag, lang))
        for section in self.open_sections:
            if lang:
                self.langs[section].add(lang)
            if a.get("href"):
                self.hrefs[section].append(a["href"])
            if tag == "img" and a.get("src"):
                current = self.lang_stack[-1][1] if self.lang_stack else "both"
                self.imgs[section].add(current)
        for key in ("src", "href"):
            value = a.get(key, "")
            if value and (key == "src" or tag == "link") and re.match(r"^(https?:)?//", value):
                self.external.append(f"<{tag} {key}={value}>")
        if a.get("style"):
            self.styles.append(a["style"])
        if tag == "style":
            self.in_style = True

    def handle_endtag(self, tag):
        if tag == "style":
            self.in_style = False
        if tag in VOID:
            return
        while self.stack:
            top, opened = self.stack.pop()
            if self.lang_stack and self.lang_stack[-1][0] == top and top == tag:
                self.lang_stack.pop()
            if opened and self.open_sections and self.open_sections[-1] == opened:
                self.open_sections.pop()
            if top == tag:
                break

    def handle_data(self, data):
        if self.in_style:
            self.styles.append(data)
        for section in self.open_sections:
            self.text[section] += data


site_html = read("docs/index.html")
site = SiteParser()
site.feed(site_html)


def section_ok(name: str) -> bool:
    if site.langs[name] < {"en", "pt-BR"}:
        return False
    text, hrefs = site.text[name], site.hrefs[name]
    if name == "hero":
        return "Prancheta" in text and "icon" in site_html and bool(re.search(r"<h1>", site_html))
    if name == "shelf":
        return {"en", "pt-BR"} <= site.imgs[name]
    if name == "download":
        return RELEASES_URL in hrefs
    if name == "install":
        return "curl -fsSL" in text and "install.sh" in text
    if name == "first-open":
        return XATTR in text and "Open Anyway" in text and "Abrir Mesmo Assim" in text
    if name == "faq":
        return "Windows" in text and "Linux" in text
    if name == "repository":
        return REPO_URL in hrefs
    return True


check(
    "site has every section in both languages",
    bool(site_html)
    and 'lang="en"' in site_html
    and all(section_ok(s) for s in SECTIONS)
    and 'href="https://github.com/LucasRuon/prancheta/releases/latest"' in site_html,
)
check("site download links releases/latest", RELEASES_URL in site.hrefs["download"])

# Anything the page loads by itself: src, <link href>, CSS url()/@import and fetch().
absolute = re.compile(r"^\s*(https?:)?//")
leaks = list(site.external)
css = "\n".join(site.styles)
for ref in re.findall(r"url\(\s*['\"]?([^'\")]+)", css):
    if absolute.match(ref):
        leaks.append(f"css url({ref})")
for ref in re.findall(r"@import\s+(?:url\()?\s*['\"]?([^'\");\s]+)", css):
    if absolute.match(ref):
        leaks.append(f"@import {ref}")
scripts = site_html + "\n" + read("docs/site.js") + "\n" + read("docs/lang.js")
for ref in re.findall(r"fetch\(\s*['\"`]([^'\"`]+)", scripts):
    if absolute.match(ref):
        leaks.append(f"fetch {ref}")
for ref in re.findall(r"\b(?:import|from)\s*\(?\s*['\"]([^'\"]+)", scripts):
    if absolute.match(ref):
        leaks.append(f"import {ref}")
check("site loads nothing from other domains", bool(site_html) and not leaks)
for leak in leaks:
    print(f"   {leak}")

# ----------------------------------------------------------- CONTRIBUTING

contributing = read("CONTRIBUTING.md")
lowered = contributing.lower()
check(
    "CONTRIBUTING.md states the language rules",
    bool(contributing)
    and "english" in lowered
    and all(word in lowered for word in ("code", "comments", "commits", "release notes"))
    and ("pull requests" in lowered or "prs" in lowered)
    and "Localizable.xcstrings" in contributing
    and "pt-BR" in contributing
    and all(name in contributing for name in (
        "Tests/run.sh", "check-localizations.py", "check-hardcoded-strings.py", "check-comments.py")),
)

sys.exit(1 if failures else 0)
