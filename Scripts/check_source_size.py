from pathlib import Path
import subprocess
import sys


def check():
    sources = subprocess.check_output([
        "git", "ls-files", "-z", "Package.swift", "Sources", "Tests", "Scripts", "SDKs", "Extensions", "edge/src", "edge/test",
    ]).decode().split("\0")
    failed = False
    for name in sources:
        path = Path(name)
        if path.suffix not in {".swift", ".sh", ".py", ".js", ".mjs", ".ts"}:
            continue
        try:
            with path.open(encoding="utf-8") as source:
                lines = sum(1 for _ in source)
        except FileNotFoundError:
            continue
        if lines > 1000:
            print(f"{name} has {lines} lines (maximum 1000)", file=sys.stderr)
            failed = True
    return int(failed)


if __name__ == "__main__":
    sys.exit(check())
