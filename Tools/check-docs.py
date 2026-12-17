#!/usr/bin/env python3
"""Checks the documentation and the product site.

Usage: python3 Tools/check-docs.py

Prints one line per assertion, "✅ <label>" or "❌ <label>", and exits 1 when any
assertion fails. Covers the two READMEs, the single-page site in docs/ and
CONTRIBUTING.md. Pure standard library; reads files only.
"""
import os
import re
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
SITE_URL = "https://lucasruon.github.io/prancheta/"
RELEASES_URL = "https://github.com/LucasRuon/prancheta/releases/latest"
REPO_URL = "https://github.com/LucasRuon/prancheta"
XATTR = "xattr -dr com.apple.quarantine /Applications/Prancheta.app"
INSTALL_COMMAND = "curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | bash"

failures = 0


def check(label: str, ok: bool) -> None:
    global failures
    print(("✅ " if ok else "❌ ") + label)
    if not ok:
        failures += 1


def read(relative: str) -> str:
    path = ROOT / relative
    return path.read_text(encoding="utf-8") if path.is_file() else ""


def squash(text: str) -> str:
    """Collapses whitespace so a sentence matches across line breaks."""
    return re.sub(r"\s+", " ", text).strip()


# ---------------------------------------------------------------- Markdown

readme_en = read("README.md")
readme_pt = read("README.pt-BR.md")


def first_line(text: str) -> str:
    return text.split("\n", 1)[0]


def without_fences(text: str) -> str:
    """Markdown with fenced code blocks removed."""
    kept, in_fence = [], False
    for line in text.split("\n"):
        if line.lstrip().startswith("```"):
            in_fence = not in_fence
        elif not in_fence:
            kept.append(line)
    return "\n".join(kept)


def heading_list(text: str) -> list[tuple[int, str]]:
    """(level, title) of every Markdown heading outside fenced code blocks."""
    found = []
    for line in without_fences(text).split("\n"):
        m = re.match(r"^(#{1,6})\s+(.*\S)\s*$", line)
        if m:
            found.append((len(m.group(1)), m.group(2)))
    return found


def section_of(text: str, titles: tuple[str, ...]) -> str:
    """Body of the section whose heading is one of `titles`, up to the next heading
    of the same or a higher level. Empty when there is no such heading."""
    lines = without_fences(text).split("\n")
    for start, line in enumerate(lines):
        m = re.match(r"^(#{1,6})\s+(.*\S)\s*$", line)
        if m and m.group(2) in titles:
            level, body = len(m.group(1)), []
            for rest in lines[start + 1:]:
                n = re.match(r"^(#{1,6})\s", rest)
                if n and len(n.group(1)) <= level:
                    break
                body.append(rest)
            return "\n".join(body)
    return ""


PORTUGUESE_ACCENTS = re.compile("[áàâãéêíóôõúç]", re.IGNORECASE)
# Words that are Portuguese and not English. Short words that are also English
# ("do", "no", "com", "a", "as", "me") are left out on purpose, so correct English
# such as "Do I need an account?" never trips the check.
PORTUGUESE_MARKERS = {
    "para", "pelo", "pela", "uma", "seu", "sua", "seus", "suas", "dos", "das", "nos", "nas",
    "você", "voce", "não", "nao", "também", "tambem", "recursos", "atalhos", "instalação",
    "instalacao", "privacidade", "perguntas", "frequentes", "desenvolvedores", "busca",
    "histórico", "historico", "abertura", "atualizando", "existe", "versão", "versao",
    "baixe", "abra", "arraste", "pasta", "tela", "senha", "senhas", "sobre", "então", "entao",
    "ainda", "quando", "isso", "esta", "esse", "cada", "mais", "são", "sao", "pode", "podem",
}
COMMON_ENGLISH = {
    "the", "is", "are", "of", "for", "to", "in", "on", "and", "from", "with", "your", "my",
    "why", "what", "how", "there", "does", "can", "that", "by", "a", "an", "or", "it", "i",
}


def words(text: str) -> list[str]:
    return re.findall(r"[^\W\d_]+", text.lower())


def portuguese_markers_in(text: str) -> list[str]:
    return [w for w in words(text) if w in PORTUGUESE_MARKERS]


def headings_are_english(headings: list[str]) -> bool:
    """Positive test: no Portuguese accents or marker words, and plenty of common
    English words."""
    joined = " ".join(headings)
    if PORTUGUESE_ACCENTS.search(joined) or portuguese_markers_in(joined):
        return False
    return len({w for w in words(joined) if w in COMMON_ENGLISH}) >= 10


def prose_is_portuguese(text: str) -> bool:
    """The body is Portuguese: many accented letters and many Portuguese marker words."""
    prose = re.sub(r"https?://\S+", " ", without_fences(text))
    return len(PORTUGUESE_ACCENTS.findall(prose)) >= 150 and len(portuguese_markers_in(prose)) >= 60


def prose_is_english(text: str) -> bool:
    """The body is English: plenty of common English words overall, and no paragraph
    reads as Portuguese (two Portuguese marker words or accented letters in one
    paragraph). Quoted names such as the Keychain label stay under that bar."""
    prose = re.sub(r"https?://\S+", " ", without_fences(text))
    prose = re.sub(r"`[^`]*`", " ", prose)
    if len([w for w in words(prose) if w in COMMON_ENGLISH]) < 300:
        return False
    for paragraph in re.split(r"\n\s*\n", prose):
        score = len(portuguese_markers_in(paragraph)) + len(PORTUGUESE_ACCENTS.findall(paragraph))
        if score >= 4:
            return False
    return True


levels_en = [level for level, _ in heading_list(readme_en)]
levels_pt = [level for level, _ in heading_list(readme_pt)]
sections_en = [h for h in levels_en if h in (2, 3)]
sections_pt = [h for h in levels_pt if h in (2, 3)]

check("README.md first line links README.pt-BR.md", "[Português](README.pt-BR.md)" in first_line(readme_en))
check("README.pt-BR.md first line links README.md", "[English](README.md)" in first_line(readme_pt))
check(
    "READMEs have the same section count",
    bool(readme_en) and len(sections_en) == len(sections_pt) and levels_en == levels_pt,
)
check(
    "README.md headings are English",
    bool(readme_en) and headings_are_english([title for _, title in heading_list(readme_en)]),
)
check("README.md body is English", bool(readme_en) and prose_is_english(readme_en))
check("README.pt-BR.md is Portuguese", bool(readme_pt) and prose_is_portuguese(readme_pt))

# An image is a Markdown ![alt](src), a reference-style ![alt][ref], an HTML <img> or
# <source> with src or srcset. Tags and attributes match without regard to case and
# with either quote style.
ATTR = r"""(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))"""


def image_sources(text: str) -> list[str]:
    text = without_fences(text)
    found = []
    for tag in re.findall(r"<(?:img|source)\b[^>]*>", text, re.IGNORECASE):
        for m in re.finditer(rf"\bsrc\s*=\s*{ATTR}", tag, re.IGNORECASE):
            found.append(next(g for g in m.groups() if g is not None))
        for m in re.finditer(rf"\bsrcset\s*=\s*{ATTR}", tag, re.IGNORECASE):
            value = next(g for g in m.groups() if g is not None)
            found += [entry.split()[0] for entry in value.split(",") if entry.strip()]
    found += re.findall(r"!\[[^\]]*\]\(\s*<?([^)\s>]+)", text)
    definitions = {
        m.group(1).strip().lower(): m.group(2)
        for m in re.finditer(r"^\s*\[([^\]]+)\]:\s*<?(\S+?)>?(?:\s|$)", text, re.MULTILINE)
    }
    for m in re.finditer(r"!\[([^\]]*)\](?:\[([^\]]*)\])?(?!\()", text):
        ref = (m.group(2) or m.group(1)).strip().lower()
        if ref in definitions:
            found.append(definitions[ref])
    return found


def is_remote(source: str) -> bool:
    return bool(re.match(r"^\s*([a-z][a-z0-9+.\-]*:)?[\\/]{2}", source, re.IGNORECASE))


def normalized(source: str) -> str:
    """Repository-relative path with `.`/`..` resolved, query and fragment dropped."""
    path = unquote(re.split(r"[?#]", source.strip(), maxsplit=1)[0])
    return os.path.normpath(path)


def local_images(text: str) -> list[str]:
    return [normalized(s) for s in image_sources(text) if not is_remote(s)]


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


def first_open_ok(text: str, heading: str, needles: tuple[tuple[str, ...], ...]) -> bool:
    """The first-open section holds every needle (one of each group) and the site address."""
    body = section_of(text, (heading,))
    return bool(body) and XATTR in body and SITE_URL in body and all(
        any(option in body for option in group) for group in needles
    )


check(
    "READMEs have the first-open steps",
    first_open_ok(readme_en, "On first open", (("Open Anyway",), ("Privacy & Security",), ("notarized",)))
    and first_open_ok(
        readme_pt, "Na primeira abertura", (("Abrir Mesmo Assim",), ("Privacidade e Segurança",), ("notarização",))
    ),
)


def answers_windows_linux(text: str, faq_heading: str, answer: str) -> bool:
    """The FAQ section names Windows and Linux, says macOS 14 only and has the literal answer."""
    faq = squash(section_of(text, (faq_heading,)))
    return all(needle in faq for needle in ("Windows", "Linux", "macOS 14", answer))


check(
    "READMEs answer Windows and Linux",
    answers_windows_linux(readme_en, "FAQ", "there is no Windows or Linux version")
    and answers_windows_linux(readme_pt, "Perguntas frequentes", "não há versão para Windows"),
)
check("READMEs link the site", SITE_URL in readme_en and SITE_URL in readme_pt)

# ------------------------------------------------------------------- Site

SECTIONS = ["hero", "shelf", "download", "install", "features",
            "first-open", "privacy", "faq", "repository"]
LANGS = ("en", "pt-BR")
VOID = {"img", "meta", "link", "br", "hr", "input", "source", "path", "circle", "rect", "ellipse",
        "base", "area", "col", "embed", "param", "track", "wbr", "line", "polyline", "polygon", "use"}


class Bucket:
    """What one section holds in one language ("shared" = outside any data-lang block)."""

    def __init__(self) -> None:
        self.text = ""
        self.imgs: list[tuple[str, str]] = []  # (src, alt)
        self.hrefs: list[str] = []
        self.h3: list[str] = []
        self.li = 0
        self.pre: list[str] = []


class SiteParser(HTMLParser):
    """Collects, per section and language, the facts the checks need, and every
    attribute of every tag for the network check."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.stack: list[tuple[str, str | None, str | None]] = []  # (tag, lang, section)
        self.buckets = {s: {l: Bucket() for l in (*LANGS, "shared")} for s in SECTIONS}
        self.langs: dict[str, set[str]] = {s: set() for s in SECTIONS}
        self.tags: list[tuple[str, dict[str, str], str | None]] = []  # tag, attrs, language
        self.images: list[tuple[str, str | None]] = []  # every <img src> with its language
        self.inline_css: list[str] = []
        self.inline_js: list[str] = []
        self.in_tag: str | None = None
        self.pre_buffers: list[tuple[str, list[str]]] = []  # (section, chunks) while inside <pre>

    def current_lang(self) -> str | None:
        for _, lang, _ in reversed(self.stack):
            if lang:
                return lang
        return None

    def current_sections(self) -> list[str]:
        return [section for _, _, section in self.stack if section]

    def _record(self, tag: str, a: dict[str, str]) -> None:
        lang = self.current_lang()
        self.tags.append((tag, a, lang))
        if tag == "img" and a.get("src") is not None:
            self.images.append((a["src"], lang))
        for section in self.current_sections():
            bucket = self.buckets[section][lang or "shared"]
            if a.get("href"):
                bucket.hrefs.append(a["href"])
            if tag == "img" and a.get("src"):
                bucket.imgs.append((a["src"], a.get("alt", "")))
            if tag == "li":
                bucket.li += 1

    def _start(self, tag: str, attrs, push: bool) -> None:
        a = {k.lower(): (v or "").strip() for k, v in attrs}
        section = a.get("id") if a.get("id") in SECTIONS else None
        lang = a.get("data-lang") or None
        if push:
            self.stack.append((tag, lang, section))
        sections = self.current_sections()
        if lang:
            for s in sections:
                self.langs[s].add(lang)
        self._record(tag, a)
        if tag in ("style", "script"):
            self.in_tag = tag
        if tag == "pre":
            for s in sections:
                self.pre_buffers.append((s, []))
        if a.get("style"):
            self.inline_css.append(a["style"])

    def handle_starttag(self, tag, attrs):
        self._start(tag, attrs, push=tag not in VOID)

    def handle_startendtag(self, tag, attrs):
        self._start(tag, attrs, push=False)

    def handle_endtag(self, tag):
        if tag in ("style", "script"):
            self.in_tag = None
        if tag in VOID or not any(t == tag for t, _, _ in self.stack):
            return
        if tag == "pre":
            lang = self.current_lang()
            for s, chunks in self.pre_buffers:
                self.buckets[s][lang or "shared"].pre.append("".join(chunks))
            self.pre_buffers = []
        while self.stack:
            top, _, _ = self.stack.pop()
            if top == tag:
                break

    def handle_data(self, data):
        if self.in_tag == "style":
            self.inline_css.append(data)
            return
        if self.in_tag == "script":
            self.inline_js.append(data)
            return
        lang = self.current_lang() or "shared"
        for section in self.current_sections():
            self.buckets[section][lang].text += data
        for _, chunks in self.pre_buffers:
            chunks.append(data)
        if self.stack and self.stack[-1][0] == "h3":
            for section in self.current_sections():
                self.buckets[section][lang].h3.append(data)


site_html = read("docs/index.html")
site = SiteParser()
site.feed(site_html)


def effective(section: str, lang: str) -> Bucket:
    """Everything a reader of `lang` sees in `section`: its own blocks plus shared markup."""
    own, shared = site.buckets[section][lang], site.buckets[section]["shared"]
    merged = Bucket()
    merged.text = own.text + " " + shared.text
    merged.imgs = own.imgs + shared.imgs
    merged.hrefs = own.hrefs + shared.hrefs
    merged.h3 = own.h3 + shared.h3
    merged.li = own.li + shared.li
    merged.pre = own.pre + shared.pre
    return merged


def basename(src: str) -> str:
    return os.path.basename(normalized(src))


FIRST_OPEN_FACTS = {
    "en": ("Open Anyway", "Privacy & Security", "notarized"),
    "pt-BR": ("Abrir Mesmo Assim", "Privacidade e Segurança", "notarização"),
}
FAQ_ANSWER = {"en": "there is no Windows or Linux version", "pt-BR": "não há versão para Windows"}
DOWNLOAD_WORD = {"en": "Download", "pt-BR": "Baixar"}
README_HREF = {"en": "/blob/main/README.md", "pt-BR": "/blob/main/README.pt-BR.md"}
ICON_FILE = {"en": "icon.png", "pt-BR": "icone.png"}
SHELF_FILE = {"en": "shelf.png", "pt-BR": "barra.png"}


def section_ok(name: str, lang: str) -> bool:
    """`name` has real content in `lang`, not one stray element."""
    own, eff = site.buckets[name][lang], effective(name, lang)
    text = squash(eff.text)
    if name != "shelf" and len(squash(own.text)) < 30:
        return False
    if name == "hero":
        return (
            "Prancheta" in text
            and "<h1" in site_html
            and any(basename(src) == ICON_FILE[lang] for src, _ in eff.imgs)
        )
    if name == "shelf":
        return any(basename(src) == SHELF_FILE[lang] for src, _ in eff.imgs)
    if name == "download":
        return RELEASES_URL in eff.hrefs and DOWNLOAD_WORD[lang] in text
    if name == "install":
        return any(squash(block).removeprefix("$ ") == INSTALL_COMMAND for block in eff.pre)
    if name == "features":
        return len(eff.h3) >= 5
    if name == "first-open":
        return any(squash(b) == XATTR for b in eff.pre) and all(f in text for f in FIRST_OPEN_FACTS[lang])
    if name == "privacy":
        return eff.li >= 3
    if name == "faq":
        question = any("Windows" in q and "Linux" in q for q in eff.h3)
        return question and "Windows" in text and "Linux" in text and FAQ_ANSWER[lang] in text
    if name == "repository":
        wanted = REPO_URL + README_HREF[lang]
        other = REPO_URL + README_HREF["pt-BR" if lang == "en" else "en"]
        return REPO_URL in eff.hrefs and wanted in eff.hrefs and other not in eff.hrefs
    return True


check(
    "site has every section in both languages",
    bool(site_html)
    and 'lang="en"' in site_html
    and all(set(LANGS) <= site.langs[s] for s in SECTIONS)
    and all(section_ok(s, l) for s in SECTIONS for l in LANGS),
)
check("site download links releases/latest", RELEASES_URL in effective("download", "en").hrefs)


def terminal_is_highlighted(html: str) -> bool:
    """Until the app is notarized, the Terminal install is the highlighted button and
    the .dmg download is the plain one (the curl installer avoids the Gatekeeper warning)."""
    match = re.search(r'<section id="download".*?</section>', html, re.S)
    if not match:
        return False
    anchors = re.findall(r'<a\b([^>]*)>', match.group(0))
    primary = [attrs for attrs in anchors if re.search(r'class="[^"]*\bprimary\b', attrs)]
    return (len(primary) == 1 and 'href="#install"' in primary[0]
            and all(RELEASES_URL not in attrs for attrs in primary))


check("site highlights the Terminal install", terminal_is_highlighted(site_html))


def site_images_ok() -> bool:
    """Every <img src> exists under docs/; English blocks use images/en/, Portuguese
    blocks images/pt-br/; both languages show at least one."""
    if not site.images:
        return False
    for src, lang in site.images:
        if is_remote(src) or not src.strip():
            return False
        path = normalized(src)
        if path.startswith("..") or os.path.isabs(path) or not (DOCS / path).is_file():
            return False
        if lang == "en" and not path.startswith("images/en/"):
            return False
        if lang == "pt-BR" and not path.startswith("images/pt-br/"):
            return False
    return {"en", "pt-BR"} <= {lang for _, lang in site.images}


check("site images exist per language", bool(site_html) and site_images_ok())

# -------------------------------------------------------- Nothing off-site

# Anything the page loads by itself must stay on its own domain: any value that
# starts with a scheme-relative or absolute URL (// , \\ , http:// ...) is a leak.
# Plain <a href> to github.com navigates, it does not load, and stays allowed.
ABSOLUTE = re.compile(r"^\s*([a-z][a-z0-9+.\-]*:)?[\\/]{2}", re.IGNORECASE)
LOADING_ATTRS = {"src", "poster", "data", "action", "formaction", "background", "longdesc", "manifest"}
LINK_HREF_TAGS = {"link", "base", "image", "use"}
JS_FILES = sorted(p for p in DOCS.rglob("*") if p.suffix in (".js", ".mjs")) if DOCS.is_dir() else []
CSS_FILES = sorted(p for p in DOCS.rglob("*.css")) if DOCS.is_dir() else []


def css_leaks(css: str, where: str) -> list[str]:
    found = []
    for m in re.finditer(r"url\(\s*(['\"]?)\s*(.*?)\s*\1\s*\)", css, re.IGNORECASE | re.DOTALL):
        if ABSOLUTE.match(m.group(2)):
            found.append(f"{where}: css url({m.group(2)})")
    for m in re.finditer(r"image-set\(([^;{}]*)", css, re.IGNORECASE):
        for quoted in re.findall(r"['\"]\s*([^'\"]+)", m.group(1)):
            if ABSOLUTE.match(quoted):
                found.append(f"{where}: css image-set {quoted}")
    for m in re.finditer(r"@import\s+(?:url\(\s*)?['\"]?\s*([^'\")\s;]+)", css, re.IGNORECASE):
        if ABSOLUTE.match(m.group(1)):
            found.append(f"{where}: @import {m.group(1)}")
    return found


def js_leaks(js: str, where: str) -> list[str]:
    found = []
    literal = re.compile(r"""['"`]\s*([a-z][a-z0-9+.\-]*:)?[\\/]{2}""", re.IGNORECASE)
    calls = (r"\bfetch\s*\(", r"\bnew\s+Image\b", r"\bsendBeacon\s*\(", r"\bXMLHttpRequest\b",
             r"\bimport\s*\(", r"\bnew\s+WebSocket\s*\(", r"\bnew\s+EventSource\s*\(",
             r"\bimportScripts\s*\(", r"\.open\s*\(", r"\.src\s*=", r"setAttribute\s*\(\s*['\"]src['\"]")
    for call in calls:
        for m in re.finditer(call, js):
            statement = js[m.start():m.start() + 300].split(";", 1)[0]
            if literal.search(statement):
                found.append(f"{where}: {m.group(0).strip()} with an absolute URL")
    for m in re.finditer(r"\b(?:import|from)\s*['\"]\s*([^'\"]+)", js):
        if ABSOLUTE.match(m.group(1)):
            found.append(f"{where}: import {m.group(1)}")
    return found


def network_leaks() -> list[str]:
    found = []
    for tag, a, _ in site.tags:
        for name, value in a.items():
            if name in LOADING_ATTRS and ABSOLUTE.match(value):
                found.append(f"<{tag} {name}={value}>")
            if name in ("srcset", "imagesrcset"):
                for entry in value.split(","):
                    if entry.strip() and ABSOLUTE.match(entry.strip().split()[0]):
                        found.append(f"<{tag} {name} ... {entry.strip()}>")
            if name in ("href", "xlink:href") and tag in LINK_HREF_TAGS and ABSOLUTE.match(value):
                found.append(f"<{tag} {name}={value}>")
            if name == "content" and a.get("http-equiv", "").lower() == "refresh":
                target = re.search(r"url\s*=\s*['\"]?\s*([^'\";]+)", value, re.IGNORECASE)
                if target and ABSOLUTE.match(target.group(1)):
                    found.append(f"<meta refresh {target.group(1)}>")
    found += css_leaks("\n".join(site.inline_css), "index.html")
    found += js_leaks("\n".join(site.inline_js), "index.html")
    for path in CSS_FILES:
        found += css_leaks(path.read_text(encoding="utf-8"), path.name)
    for path in JS_FILES:
        found += js_leaks(path.read_text(encoding="utf-8"), path.name)
    return found


leaks = network_leaks()
check("site loads nothing from other domains", bool(site_html) and not leaks)
for leak in leaks:
    print(f"   {leak}")

# ----------------------------------------------------------- CONTRIBUTING

# CONTRIBUTING.md must contain, word for word (case, backticks, bold and line breaks
# ignored), these two sentences and this heading, name the catalog file and `pt-BR`,
# list the four commands, and hold no Portuguese accented letter:
#   Code, comments, commit messages, pull requests and release notes must be in English.
#   Every UI string has an English key and a pt-BR translation in Localizable.xcstrings.
#   ## Adding a UI string
#   Tests/run.sh
#   python3 Tools/check-localizations.py
#   python3 Tools/check-hardcoded-strings.py
#   python3 Tools/check-comments.py
CONTRIBUTING_SENTENCES = (
    "Code, comments, commit messages, pull requests and release notes must be in English.",
    "Every UI string has an English key and a pt-BR translation in Localizable.xcstrings.",
)
CONTRIBUTING_COMMANDS = (
    "Tests/run.sh",
    "python3 Tools/check-localizations.py",
    "python3 Tools/check-hardcoded-strings.py",
    "python3 Tools/check-comments.py",
)


def contributing_ok(text: str) -> bool:
    if not text.strip() or PORTUGUESE_ACCENTS.search(text):
        return False
    plain = squash(re.sub(r"[`*_]", "", text)).lower()
    # Whole words only: "Encode, comments, ..." must not satisfy "Code, comments, ...".
    if not all(re.search(r"(?<!\w)" + re.escape(sentence.lower()), plain) for sentence in CONTRIBUTING_SENTENCES):
        return False
    if "Adding a UI string" not in [title for level, title in heading_list(text) if level == 2]:
        return False
    if not re.search(r"(?<![\w.])Localizable\.xcstrings\b", text) or not re.search(r"(?<![\w-])pt-BR(?![\w-])", text):
        return False
    return all(command in text for command in CONTRIBUTING_COMMANDS)


check("CONTRIBUTING.md states the language rules", contributing_ok(read("CONTRIBUTING.md")))

sys.exit(1 if failures else 0)
