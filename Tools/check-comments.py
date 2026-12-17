#!/usr/bin/env python3
"""Reject Portuguese comments, or printed/logged messages with --messages.

Usage: python3 Tools/check-comments.py [--messages] [file-or-directory ...]
Explicit paths also scan negative fixtures; repository scans exclude only the
listed fixture files. This is a language heuristic, not a general language detector.
"""
import argparse
import ast
import io
import re
import sys
import tokenize
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOCATIONS = ('Prancheta', 'Tests', 'Tools', 'scripts', 'install.sh')
SUFFIXES = {'.swift', '.py', '.sh', '.zsh', '.js', '.mjs'}
ACCENTS = re.compile('[áàâãéêíóôõúç]', re.I)
# Avoid short words shared with English, such as do, no, as, a, me and com.
MARKERS = set('para pelo pela uma seu sua seus suas dos das nos nas voce nao tambem '
              'recursos atalhos instalacao privacidade perguntas frequentes desenvolvedores '
              'busca historico abertura atualizando existe versao baixe abra arraste pasta '
              'tela senha senhas sobre entao ainda quando isso esta esse cada mais sao '
              'pode podem sem texto arquivo arquivos imagem imagens chave chaves dados '
              'mesmo mesma todos testes falhas esperado somente apenas aqui antes depois '
              'primeiro primeiro nova novo usuario usado usada fica ficam caso nome nomes '
              'naquele neste desta dessa neste nenhum nenhuma outro outra'.split())

# Test data deliberately exercises the language/literal checkers. These exact
# files are excluded only during the default repository scan, never for explicit paths.
FIXTURE_ALLOWLIST = {
    'Tests/fixtures/hardcoded/AccentsInComments.swift',
    'Tests/fixtures/hardcoded/AccentedLiteral.swift',
    'Tests/fixtures/comments/Portuguese.swift',
    'Tests/fixtures/comments/Portuguese.py',
    'Tests/fixtures/comments/Portuguese.sh',
}
# DATA, not developer prose: stored Keychain identifiers, search aliases,
# sensitive-input patterns, localized catalogs, bilingual DMG instructions,
# demo clips and the installer's Portuguese branch. Non-output data literals
# are never scanned as messages. Catalogs and RTF files are not source files.
DATA_LITERALS = {
    'Prancheta/Models/HistoryEncryption.swift': {'Prancheta: chave do histórico', 'chave-teste-'},
    # These labels are literal proof lines in checks.md and must remain unchanged.
    'Tests/AppLanguageTests.swift': {
        'relative time pt-BR: há 3 minutos',
        'lang picker: Portuguese is Português',
        'lang store: [pt-BR] reads Português',
    },
    'Tests/SearchQueryTests.swift': {
        'date:month equals data:mes and data:mês',
        'label pt-BR: type:image is Tipo: imagem',
    },
}

# These fragments are protocol data or existing command-line spellings, not prose.
DATA_FRAGMENTS = {
    'Tools/paste-to-prancheta.py': {'--sem-imagens'},
    'Tools/paste-helper.swift': {
        r'{\"arquivos\": ,\"convertidos\": ,\"antes\": ,\"depois\": }',
    },
}


def portuguese(text):
    words = re.findall(r'[^\W\d_]+', text.lower())
    return bool(ACCENTS.search(text)) or sum(w in MARKERS for w in words) >= 2


def swift_string(source, start, comments=None):
    """Consume one Swift string, including nested interpolation expressions.

    Return its end and literal prose. Expressions are data, but string literals
    within expressions (such as a ternary message) are still checked.
    """
    opener = re.match(r'(#+)?("""|")', source[start:])
    hashes, quote = opener.group(1) or '', opener.group(2)
    ending = quote + hashes
    escape = '\\' + hashes
    i = start + len(opener.group())
    chunks = []
    while i < len(source):
        if source.startswith(escape + '(', i):
            i += len(escape) + 1
            depth = 1
            while i < len(source) and depth:
                if re.match(r'(#+)?"', source[i:]):
                    i, nested = swift_string(source, i, comments)
                    chunks.append(nested)
                elif source.startswith('/*', i):
                    begin, nesting = i, 1
                    i += 2
                    while i < len(source) and nesting:
                        if source.startswith('/*', i): nesting += 1; i += 2
                        elif source.startswith('*/', i): nesting -= 1; i += 2
                        else: i += 1
                    if comments is not None: comments.append((begin, i))
                elif source.startswith('//', i):
                    begin = i
                    end = source.find('\n', i)
                    i = len(source) if end < 0 else end
                    if comments is not None: comments.append((begin, i))
                else:
                    if source[i] == '(': depth += 1
                    elif source[i] == ')': depth -= 1
                    i += 1
            chunks.append(' ')
        elif source.startswith(escape, i):
            chunks.append(source[i:i + len(escape) + 1])
            i += len(escape) + 1
        elif source.startswith(ending, i):
            return i + len(ending), ''.join(chunks)
        else:
            chunks.append(source[i])
            i += 1
    return i, ''.join(chunks)


def lex(source, shell=False):
    """Yield (kind, start, end) for comments, strings and code tokens.

    Keep offsets for accurate diagnostics. Swift raw/multiline strings and
    nested block comments are consumed whole, so URLs are not comments.
    """
    i = 0
    while i < len(source):
        start = i
        if not shell and source.startswith('//', i):
            i = source.find('\n', i)
            if i < 0: i = len(source)
            yield 'comment', start, i
        elif not shell and source.startswith('/*', i):
            depth = 1
            i += 2
            while i < len(source) and depth:
                if source.startswith('/*', i): depth += 1; i += 2
                elif source.startswith('*/', i): depth -= 1; i += 2
                else: i += 1
            yield 'comment', start, i
        elif shell and source[i] == '#' and (i == 0 or source[i-1].isspace()):
            i = source.find('\n', i)
            if i < 0: i = len(source)
            yield 'comment', start, i
        else:
            if not shell and re.match(r'(#+)?"', source[i:]):
                comments = []
                i, _ = swift_string(source, i, comments)
                yield 'string', start, i
                for a, b in comments: yield 'comment', a, b
                continue
            match = re.match(r'(#+)?("""|"|\'|`)', source[i:])
            if match:
                hashes, quote = match.group(1) or '', match.group(2)
                ending = quote + hashes
                i += len(match.group())
                while i < len(source):
                    if source.startswith('\\' + hashes, i) and (quote != "'" or not shell):
                        i += len(hashes) + 2
                    elif source.startswith(ending, i):
                        i += len(ending)
                        break
                    else: i += 1
                yield 'string', start, i
            elif source[i].isalpha() or source[i] == '_':
                i += 1
                while i < len(source) and (source[i].isalnum() or source[i] == '_'): i += 1
                yield 'word', start, i
            else:
                i += 1
                yield 'symbol', start, i


def python_comments(source):
    lines = source.splitlines(keepends=True)
    starts = [0]
    for line in lines: starts.append(starts[-1] + len(line))
    for token in tokenize.generate_tokens(io.StringIO(source).readline):
        if token.type == tokenize.COMMENT:
            yield starts[token.start[0]-1] + token.start[1], token.string
    tree = ast.parse(source)
    for node in ast.walk(tree):
        if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
            if node.body and isinstance(node.body[0], ast.Expr):
                value = node.body[0].value
                if isinstance(value, ast.Constant) and isinstance(value.value, str):
                    yield starts[value.lineno-1] + value.col_offset, value.value



def python_literal_parts(node):
    """Literal output prose, excluding variable values and dictionary keys."""
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        yield node.value
    elif isinstance(node, ast.JoinedStr):
        for part in node.values:
            yield from python_literal_parts(part.value if isinstance(part, ast.FormattedValue) else part)
    elif isinstance(node, ast.BinOp):
        yield from python_literal_parts(node.left)
        yield from python_literal_parts(node.right)
    elif isinstance(node, ast.IfExp):
        yield from python_literal_parts(node.body)
        yield from python_literal_parts(node.orelse)
    elif isinstance(node, ast.Call):
        if isinstance(node.func, ast.Attribute):
            yield from python_literal_parts(node.func.value)
        for arg in node.args:
            yield from python_literal_parts(arg)


def python_messages(source):
    lines = source.splitlines(keepends=True)
    starts = [0]
    for line in lines: starts.append(starts[-1] + len(line))
    for node in ast.walk(ast.parse(source)):
        if not isinstance(node, ast.Call): continue
        name = node.func.id if isinstance(node.func, ast.Name) else getattr(node.func, 'attr', '')
        if name not in {'print', 'printf', 'exit', 'write', 'ValueError', 'RuntimeError'}: continue
        value = ' '.join(part for arg in node.args for part in python_literal_parts(arg))
        yield starts[node.lineno-1] + node.col_offset, value


def swift_messages(source):
    tokens = list(lex(source))
    for index, (kind, start, end) in enumerate(tokens):
        if kind != 'word' or source[start:end] not in {'print', 'NSLog', 'section', 'expect', 'write', 'precondition', 'preconditionFailure'}: continue
        name = source[start:end]
        j = index + 1
        while j < len(tokens) and source[tokens[j][1]:tokens[j][2]].isspace(): j += 1
        if j == len(tokens) or source[tokens[j][1]:tokens[j][2]] != '(': continue
        depth, argument, strings = 0, 0, []
        for token_kind, a, b in tokens[j:]:
            value = source[a:b]
            if token_kind == 'symbol':
                if value in '([{': depth += 1
                elif value in ')]}': depth -= 1
                elif value == ',' and depth == 1: argument += 1
                if depth == 0: break
            elif token_kind == 'string' and (argument == 2 if name == 'expect' else argument == 1 if name == 'precondition' else True):
                strings.append((a, swift_string(source, a)[1]))
        if strings:
            yield strings[0][0], ' '.join(value for _, value in strings)



def shell_messages(source):
    # Join command arguments so two separate marker words still trigger the rule.
    active, start, parts = False, 0, []
    for kind, a, b in lex(source, shell=True):
        value = source[a:b]
        if kind == 'word' and value in {'echo', 'printf', 'print'} and not active:
            active, start, parts = True, a, []
        elif kind == 'symbol' and value in '\n;|':
            if a == 0 or source[a-1] != '\\':
                if active: yield start, ' '.join(parts)
                active, parts = False, []
        elif active and kind == 'string': parts.append(value.strip("'\""))
        elif active and kind == 'word': parts.append(value)
    if active: yield start, ' '.join(parts)


def entries(path, source, messages):
    if path.suffix == '.py':
        yield from (python_messages(source) if messages else python_comments(source))
    elif messages:
        yield from (shell_messages(source) if path.suffix in {'.sh', '.zsh'} else swift_messages(source))
    else:
        for kind, a, b in lex(source, shell=path.suffix in {'.sh', '.zsh'}):
            if kind == 'comment': yield a, source[a:b]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--messages', action='store_true')
    parser.add_argument('paths', nargs='*', type=Path)
    args = parser.parse_args()
    paths = args.paths or [ROOT / name for name in LOCATIONS]
    files = sorted({f for path in paths for f in (path.rglob('*') if path.is_dir() else [path])
                    if f.suffix in SUFFIXES})
    failed = False
    for path in files:
        relative = path.resolve().relative_to(ROOT).as_posix() if path.resolve().is_relative_to(ROOT) else str(path)
        if not args.paths and relative in FIXTURE_ALLOWLIST: continue
        source = path.read_text(encoding='utf-8')
        for offset, value in entries(path, source, args.messages):
            if args.messages and value in DATA_LITERALS.get(relative, set()): continue
            for fragment in DATA_FRAGMENTS.get(relative, set()):
                value = value.replace(fragment, '')
            if portuguese(value):
                line = source.count('\n', 0, offset) + 1
                print(f'{relative}:{line}: Portuguese {"message" if args.messages else "comment"}: {value.strip()}')
                failed = True
    if not failed: print('All messages are English' if args.messages else 'All comments are English')
    return int(failed)


if __name__ == '__main__':
    sys.exit(main())
