import io
import re
import subprocess
import sys
import tokenize

SCRIPT_PATTERNS = ("*.js", "*.mjs", "*.jsonc")
PYTHON_PATTERNS = ("*.py",)
MARKUP_PATTERNS = ("*.svg", "*.xml", "*.html")
CDATA = re.compile(r"<!\[CDATA\[.*?\]\]>", re.DOTALL)
REGEX_PREFIX = set("(,=:[!&|?{};+-*%<>~^") | {""}
REGEX_KEYWORDS = {"return", "typeof", "case", "do", "else", "in", "of", "new", "delete", "void", "throw", "yield", "await"}


def python_comments(text):
    found = []
    try:
        for token in tokenize.generate_tokens(io.StringIO(text).readline):
            if token.type != tokenize.COMMENT:
                continue
            line = token.start[0]
            if line == 1 and token.start[1] == 0 and token.string.startswith("#!"):
                continue
            found.append(line)
    except (tokenize.TokenError, SyntaxError, IndentationError) as error:
        found.append(f"cannot be tokenized ({error})")
    return found


def previous_word(text, end):
    start = end
    while start > 0 and (text[start - 1].isalnum() or text[start - 1] in "_$"):
        start -= 1
    return text[start:end]


def script_comments(text):
    found = []
    braces = []
    last = ""
    i = 0
    n = len(text)
    line = 1

    def skip_quoted(i, quote):
        nonlocal line
        i += 1
        while i < n and text[i] != quote:
            if text[i] == "\\":
                i += 1
            elif text[i] == "\n":
                line += 1
            i += 1
        return i + 1

    def skip_template(i):
        nonlocal line
        while i < n:
            c = text[i]
            if c == "\\":
                i += 2
                continue
            if c == "\n":
                line += 1
            if c == "`":
                return i + 1, False
            if text.startswith("${", i):
                return i + 2, True
            i += 1
        return i, False

    def skip_regex(i):
        i += 1
        in_class = False
        while i < n and text[i] != "\n":
            c = text[i]
            if c == "\\":
                i += 2
                continue
            if c == "[":
                in_class = True
            elif c == "]":
                in_class = False
            elif c == "/" and not in_class:
                return i + 1
            i += 1
        return i

    while i < n:
        c = text[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if c.isspace():
            i += 1
            continue
        if line == 1 and i == 0 and text.startswith("#!"):
            i = text.find("\n")
            i = n if i < 0 else i
            continue
        if text.startswith("//", i) or text.startswith("/*", i):
            found.append(line)
            end = text.find("\n", i) if text[i + 1] == "/" else text.find("*/", i + 2)
            if end < 0:
                break
            if text[i + 1] == "*":
                line += text.count("\n", i, end)
                end += 2
            i = end
            continue
        if c in "'\"":
            i = skip_quoted(i, c)
            last = "a"
            continue
        if c == "`":
            i, opened = skip_template(i + 1)
            if opened:
                braces.append("template")
            last = "a"
            continue
        if c == "/":
            word = previous_word(text, i) if last == "a" else ""
            if last in REGEX_PREFIX or word in REGEX_KEYWORDS:
                i = skip_regex(i)
                last = "a"
                continue
        if c == "{":
            braces.append("code")
        elif c == "}" and braces:
            if braces.pop() == "template":
                i, opened = skip_template(i + 1)
                if opened:
                    braces.append("template")
                last = "a"
                continue
        last = "a" if (c.isalnum() or c in "_$)]}") else c
        i += 1
    return found


def markup_comments(text):
    found = []
    for match in re.finditer(r"<!--", CDATA.sub(lambda m: re.sub(r"[^\n]", " ", m.group()), text)):
        found.append(text.count("\n", 0, match.start()) + 1)
    return found


SCANNERS = ((SCRIPT_PATTERNS, script_comments), (PYTHON_PATTERNS, python_comments), (MARKUP_PATTERNS, markup_comments))


def read(path, staged):
    if staged:
        return subprocess.run(["git", "show", f":{path}"], capture_output=True, check=True).stdout.decode("utf-8", "replace")
    with open(path, encoding="utf-8", errors="replace") as handle:
        return handle.read()


def main(argv):
    staged = argv[1:] == ["--staged"]
    hits = []
    for patterns, scanner in SCANNERS:
        listed = subprocess.run(["git", "ls-files", "-z", "--", *patterns], capture_output=True, check=True).stdout
        for path in filter(None, listed.decode().split("\0")):
            try:
                text = read(path, staged)
            except FileNotFoundError:
                continue
            hits.extend(f"{path}:{where}" for where in scanner(text))
    print("\n".join(hits))


if __name__ == "__main__":
    main(sys.argv)
