---
name: verify
description: Build, launch and drive the real Verdict app and its Decisions API with test data only, without touching the installed copy's settings. Use to see a change to the app, the server or an SDK work outside the test suite.
---

# Run Verdict

`Scripts/check.sh` answers "ready for a pull request?". This answers "does the app work?". Run every block from the repository root, in one shell, on an Apple silicon Mac with Xcode 26, CMake, Python 3.10+ and Node.js 24.

## Get the test model

Decider Flash is a 5.2 GB download and needs about 6 GB of free memory. The download needs the [Hugging Face CLI](https://huggingface.co/docs/huggingface_hub/en/guides/cli). Skip this when the file is there.

```sh
MODEL="$HOME/models/gguf/pplx-decider-flash-v1.3-GGUF/pplx-decider-flash-v1.3-Q8_0.gguf"
[ -f "$MODEL" ] || hf download py-model/pplx-decider-flash-v1.3-GGUF "$(basename "$MODEL")" --revision 044f697 --local-dir "$(dirname "$MODEL")"
```

## Build

`build_server.sh` takes several minutes the first time and is quick after that. Keep the bundle id: it separates this copy's preferences from the installed app's.

```sh
Scripts/build_server.sh
BUILD_NUMBER=1 BUNDLE_ID=com.pymodel.verdict.verify Scripts/package_app.sh debug
```

Expect `Created …/build/Verdict.app`.

## Start

Every Verdict build reads the same `~/Library/Application Support/Verdict/config.json`, whatever its bundle id. Give the app a temporary home so that it cannot change the real settings, logs or crash reports. Every config key below is required except the last three.

```sh
VERIFY=$(mktemp -d)
mkdir -p "$VERIFY/Library/Application Support/Verdict"
cat > "$VERIFY/Library/Application Support/Verdict/config.json" <<JSON
{
  "port": 18012,
  "modelPath": "$MODEL",
  "modelAlias": "pplx-decider-flash-v1.3",
  "contextSize": 16384,
  "parallelSlots": 1,
  "batchSize": 16384,
  "kvCacheType": "q8_0",
  "runtimeTuning": "manual",
  "mmprojPath": null
}
JSON
lsof -nP -iTCP:18012 -sTCP:LISTEN && echo "Port 18012 is busy. Stop that server first, or you will test it instead of this build."
open -n --env CFFIXED_USER_HOME="$VERIFY" build/Verdict.app
for _ in $(seq 60); do curl -fs http://127.0.0.1:18012/health && break; sleep 1; done
```

Expect `{"status":"ok","sleeping":false}` within a minute. The Verdict window opens and the menu bar icon shows Ready. If not, read `$VERIFY/Library/Logs/Verdict/server.log`.

## Exercise

```sh
curl -s http://127.0.0.1:18012/v1/decisions -H 'Content-Type: application/json' -d '{
  "state": "The battery stopped charging after two weeks.",
  "questions": {"defect": {"type": "noul", "instructions": "Does the review report a product defect?"}}
}'
export VERDICT_ENDPOINT=http://127.0.0.1:18012/v1/decisions
python3 -B SDKs/python/example.py
node SDKs/typescript/example.mjs
```

Expect `defect` above 0.5. Both examples print a fruit probability above 0.9 and `Color green`.

For a change to a window, open **Decide** (⌘4) in this copy, select **Load example**, then **Run Decision**.

## Make it fail

A bad request must get an error, never a score.

```sh
curl -s -w ' [%{http_code}]\n' http://127.0.0.1:18012/v1/decisions -H 'Content-Type: application/json' \
  -d '{"state":"x","questions":{"q":{"type":"maybe","instructions":"?"}}}'
```

Expect `questions.q: \"type\" must be one of: choice, score, noul` and `[400]`.

## Stop

Quit the app instead of killing it: a killed app leaves `llama-server` running.

```sh
osascript -e 'quit app id "com.pymodel.verdict.verify"'
sleep 3
curl -s http://127.0.0.1:18012/health || echo stopped
defaults delete com.pymodel.verdict.verify
rm -rf "${VERIFY:?}"
unset VERDICT_ENDPOINT
```

Expect `stopped`.

After a change to `patches/`, also run the [server checks](../../../REFERENCE.md#build-from-source).
