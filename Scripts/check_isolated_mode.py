"""Checks isolated mode against separate mode on a running Verdict server with Decider v1.3.

usage: python3 -I Scripts/check_isolated_mode.py [base_url]   (default http://127.0.0.1:8012)

Fails when a one-question request answers differently in the two modes, when isolated answers are not
deterministic, when an invalid mode is accepted, when a request over the per-prompt question limit and the
per-slot context loses answers, when one long question among short ones stays in a prompt whose padded recurrent pass
outgrows a ubatch, or when isolated answers drift further from separate ones than Decider's own isolated mode does.

Run it against a server started with Verdict's launch flags, where the ubatch equals the per-slot context. /props does
not report batch sizes, so the long-question check uses the per-slot context as the ubatch: it builds a prompt whose
raw tokens fit that limit and whose padded pass does not. On a server with a smaller ubatch the raw prompt can already
be split for its size, and that check no longer isolates the padded-work split.
"""
import json
import sys
import time
import urllib.error
import urllib.request

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8012").rstrip("/")
URL = BASE + "/v1/decisions"
YES_NO = {"true": "Yes", "false": "No"}
RELATION = {"supported": "The evidence states or directly implies the claim",
            "contradicted": "The evidence states the opposite",
            "unsupported": "The evidence is silent or too vague"}
EVIDENCE = ("Verdict is a macOS menu bar app. It serves the Decisions API on the loopback address by default. "
            "Network access is off until you turn it on. It checks every model file against a pinned SHA-256, "
            "restarts a crashed server up to three times, and checks for signed updates once a day. ") * 12
CLAIMS = ["The server binds to the loopback address by default.", "Network access is on by default.",
          "Model files are checked against a pinned SHA-256.", "A crashed server is restarted up to five times.",
          "Updates are checked once a week.", "The app runs in the menu bar."]
failures = []


def post(body):
    request = urllib.request.Request(URL, json.dumps(body).encode(), {"Content-Type": "application/json"})
    started = time.perf_counter()
    try:
        with urllib.request.urlopen(request, timeout=900) as response:
            return response.status, json.load(response), time.perf_counter() - started
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or b"{}"), time.perf_counter() - started


def ask(state, questions, mode):
    status, out, seconds = post({"model": "x", "state": state, "questions": questions, "mode": mode})
    if status != 200:
        raise SystemExit(f"{mode} request failed with {status}: {json.dumps(out)[:300]}")
    return out, seconds


def probabilities(answer):
    values = answer.get("probabilities")
    if isinstance(values, dict):
        return values
    if isinstance(values, list):
        return dict(enumerate(values))
    return {"true": answer["noul"], "false": 1 - answer["noul"]}


def check(name, ok, detail=""):
    print(("PASS  " if ok else "FAIL  ") + name + (f"  ({detail})" if detail else ""))
    if not ok:
        failures.append(name)


for state in ("The battery stopped charging after two weeks.", EVIDENCE):
    question = {"defect": {"type": "noul", "instructions": "Does the text report a product defect?", "criteria": YES_NO}}
    separate, _ = ask(state, question, "separate")
    isolated, _ = ask(state, question, "isolated")
    check(f"one question answers the same in both modes ({len(state)} chars of state)",
          isolated["answers"] == separate["answers"] and isolated.get("mode") == "isolated",
          f"{separate['answers']['defect']} vs {isolated['answers']['defect']}")

questions = {}
for i, claim in enumerate(CLAIMS):
    questions[f"relation_{i}"] = {"type": "choice", "instructions": f"claim {i}: {claim}", "criteria": RELATION}
    questions[f"subject_{i}"] = {"type": "noul", "instructions": f"Does the evidence discuss the subject of: {claim}",
                                 "criteria": YES_NO}
state = {"claims": CLAIMS, "evidence": EVIDENCE}
separate, t_separate = ask(state, questions, "separate")
isolated, t_isolated = ask(state, questions, "isolated")
again, _ = ask(state, questions, "isolated")
check("isolated answers are deterministic", again["answers"] == isolated["answers"])

drift = max(abs(probabilities(separate["answers"][k])[o] - p)
            for k in questions for o, p in probabilities(isolated["answers"][k]).items())
agree = sum(max(probabilities(separate["answers"][k]).items(), key=lambda item: item[1])[0]
            == max(probabilities(isolated["answers"][k]).items(), key=lambda item: item[1])[0] for k in questions)
check("isolated stays close to separate", drift < 0.35 and agree >= 0.9 * len(questions),
      f"{agree}/{len(questions)} top answers agree, max |dp| {drift:.3f}")
print(f"      {len(questions)} questions: separate {t_separate:.2f} s / {separate['usage']['input_tokens']} tokens, "
      f"isolated {t_isolated:.2f} s / {isolated['usage']['input_tokens']} tokens")

status, out, _ = post({"model": "x", "state": "text", "questions": {"a": {"type": "noul", "instructions": "?"}},
                       "mode": "joint"})
check("an unknown mode is rejected", status == 400, str(status))

with urllib.request.urlopen(BASE + "/props", timeout=30) as response:
    n_ctx = json.load(response)["default_generation_settings"]["n_ctx"]
filler = " Count it even when the number is written out in words, in a list, in a table or inside a longer number."
repeats = 1 + n_ctx // (140 * 20)
many = {f"n{i}": {"type": "noul", "instructions": f"Does the text mention the number {i}?" + filler * repeats,
                  "criteria": YES_NO} for i in range(140)}
out, _ = ask("Numbers in this note: " + ", ".join(str(i) for i in range(0, 140, 7)), many, "isolated")
check("a request over the per-prompt question and token limits is answered in full",
      set(out["answers"]) == set(many) and out["usage"]["input_tokens"] > n_ctx,
      f"{len(out['answers'])}/{len(many)} answers, {out['usage']['input_tokens']} tokens read, {n_ctx} per slot")

note = "Numbers in this note: " + ", ".join(str(i) for i in range(0, 16, 3))
short = {f"n{i}": {"type": "noul", "instructions": f"Does the text mention the number {i}?", "criteria": YES_NO}
         for i in range(16)}
skewed = dict(short, n8=dict(short["n8"], instructions=short["n8"]["instructions"] + filler * (n_ctx // 80)))
read = {name: ask(note, qs, "isolated")[0]["usage"]["input_tokens"]
        for name, qs in (("short", short), ("lone_short", {"n8": short["n8"]}), ("lone_long", {"n8": skewed["n8"]}))}
one_prompt = read["short"] - read["lone_short"] + read["lone_long"]
out, _ = ask(note, skewed, "isolated")
check("one long question among short ones is split off before the padded pass outgrows a ubatch",
      set(out["answers"]) == set(skewed) and one_prompt < n_ctx and out["usage"]["input_tokens"] > one_prompt,
      f"{out['usage']['input_tokens']} tokens read, {one_prompt} in one prompt, {n_ctx} per slot")

print(f"{len(failures)} failure(s)")
sys.exit(1 if failures else 0)
