"""Benchmark separate and isolated decision modes on a running Verdict server.

usage: python3 -I Scripts/bench_decision_modes.py http://127.0.0.1:<port> [repeats]   (repeats default 3)

Asks 1, 4, 16 and 64 yes/no questions about a long state (this repository's README, about 6,000 tokens) in each
mode, after one warm-up request per shape. Prints a Markdown table: median latency, tokens read, the speedup of
isolated mode, the largest probability gap between the two modes and the number of top answers that differ.
Run it on an otherwise idle server: other requests on the same GPU inflate both modes.
"""
import argparse
import json
import statistics
import time
import urllib.request
from pathlib import Path


def positive_int(text):
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError(f"must be at least 1, got {value}")
    return value


parser = argparse.ArgumentParser(description="Benchmark separate and isolated decision modes on a running server.")
parser.add_argument("base_url", help="server base URL, for example http://127.0.0.1:8012")
parser.add_argument("repeats", nargs="?", type=positive_int, default=3, help="timed runs per shape (default 3)")
args = parser.parse_args()
BASE = args.base_url.rstrip("/")
REPEATS = args.repeats
STATE = (Path(__file__).resolve().parent.parent / "README.md").read_text(encoding="utf-8")
TOPICS = ["installing the app", "building from source", "a menu bar icon", "an API key", "images", "Swift",
          "a release process", "notarization", "port 8080", "llama.cpp", "a Python script", "a crash report",
          "Apple Silicon", "a license", "isolated mode", "a test suite"]


def questions(n):
    return {f"q{i}": {"type": "noul",
                      "instructions": f"The text mentions {TOPICS[i % len(TOPICS)]}" + (f" (check {i // len(TOPICS)})" if i >= len(TOPICS) else ""),
                      "criteria": {"true": "Mentioned", "false": "Not mentioned"}} for i in range(n)}


def ask(qs, mode):
    body = {"model": "jev-latest", "state": {"content": STATE}, "questions": qs}
    if mode == "isolated":
        body["mode"] = "isolated"
    request = urllib.request.Request(BASE + "/v1/decisions", json.dumps(body).encode(), {"Content-Type": "application/json"})
    started = time.perf_counter()
    with urllib.request.urlopen(request, timeout=1800) as response:
        out = json.load(response)
    elapsed = time.perf_counter() - started
    if mode == "isolated" and out.get("mode") != "isolated":
        raise SystemExit(f"server answered isolated request in {out.get('mode')!r}")
    return elapsed, out["usage"]["input_tokens"], {k: float(v["noul"]) for k, v in out["answers"].items()}


with urllib.request.urlopen(BASE + "/props", timeout=30) as response:
    model = Path(json.load(response)["model_path"]).name
print(f"model `{model}`, {REPEATS} repeats, median latency\n")
print("| questions | separate | isolated | speedup | tokens read (separate / isolated) | largest gap | top answers differ |")
print("|---:|---:|---:|---:|---:|---:|---:|")
for n in (1, 4, 16, 64):
    qs = questions(n)
    rows = {}
    for mode in ("separate", "isolated"):
        ask(qs, mode)
        runs = [ask(qs, mode) for _ in range(REPEATS)]
        rows[mode] = (statistics.median(r[0] for r in runs), runs[-1][1], runs[-1][2])
    sep, iso = rows["separate"], rows["isolated"]
    gap = max(abs(sep[2][k] - iso[2][k]) for k in qs)
    flips = sum((sep[2][k] >= 0.5) != (iso[2][k] >= 0.5) for k in qs)
    print(f"| {n} | {sep[0]:.2f} s | {iso[0]:.2f} s | {sep[0] / iso[0]:.1f}× | {sep[1]:,} / {iso[1]:,} | {gap:.3f} | {flips} of {n} |")
