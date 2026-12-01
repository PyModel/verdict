import html
import re
import sys
from pathlib import Path

SECTION_TITLES = {
    "Features": "New",
    "Bug Fixes": "Fixes",
    "Performance Improvements": "Faster",
}
HIDDEN_SCOPES = {"ci", "edge", "release", "site"}
ENTRY = re.compile(r"^\* (?:\*\*(?P<scope>[^*]+):\*\* )?(?P<text>.+?)(?: \(\[[^\]]*\]\([^)]*\)\))*$")


def version_section(changelog: str, version: str) -> str:
    heading = re.compile(r"^## \[?" + re.escape(version) + r"\]?[ (]", re.MULTILINE)
    start = heading.search(changelog)
    if start is None:
        raise LookupError(f"CHANGELOG.md has no section for {version}")
    end = re.compile(r"^## ", re.MULTILINE).search(changelog, start.end())
    return changelog[start.end():end.start() if end else len(changelog)]


def release_notes(changelog: str, version: str) -> str:
    groups: list[tuple[str, list[str]]] = []
    for line in version_section(changelog, version).splitlines():
        if line.startswith("### "):
            title = line[4:].strip()
            groups.append((SECTION_TITLES.get(title, title), []))
            continue
        match = ENTRY.match(line.strip())
        if not match or not groups or match["scope"] in HIDDEN_SCOPES:
            continue
        text = match["text"].strip()
        groups[-1][1].append(text[:1].upper() + text[1:])

    parts = []
    for title, entries in groups:
        if not entries:
            continue
        items = "".join(f"<li>{html.escape(entry)}</li>" for entry in entries)
        parts.append(f"<h3>{html.escape(title)}</h3><ul>{items}</ul>")
    if not parts:
        parts.append("<p>Small fixes and improvements.</p>")
    return "\n".join(parts) + "\n"


def main() -> int:
    if len(sys.argv) not in (2, 3):
        print("usage: release_notes.py <version> [CHANGELOG.md]", file=sys.stderr)
        return 2
    path = Path(sys.argv[2] if len(sys.argv) == 3 else "CHANGELOG.md")
    try:
        sys.stdout.write(release_notes(path.read_text(encoding="utf-8"), sys.argv[1]))
    except LookupError as error:
        print(f"release_notes: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
