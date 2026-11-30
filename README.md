# Verdict

A menu bar app that runs a Decider decision model on your Mac and serves the Decisions API at
`http://127.0.0.1:<port>/v1/decisions`. It bundles a llama.cpp server with support for Decider v1.3
(protocol v4: non-causal attention, chunked readouts) and runs it as a child process.

Verdict is not made by or affiliated with Perplexity AI.

## Requirements

- Apple silicon Mac, macOS 14 or later
- The model files (not bundled), by default in `~/models/gguf/pplx-decider-flash-v1.3-GGUF/`:
  `pplx-decider-flash-v1.3-Q8_0.gguf` and `mmproj-pplx-decider-flash-v1.3-BF16.gguf` from
  [vblanco/pplx-decider-flash-v1.3-GGUF](https://huggingface.co/vblanco/pplx-decider-flash-v1.3-GGUF)
  (an unofficial conversion of [perplexity-ai/pplx-decider-flash-v1.3](https://huggingface.co/perplexity-ai/pplx-decider-flash-v1.3))

## Build

```sh
Scripts/build_server.sh      # llama-server from ~/Projects/open-source/llama.cpp-decider (override with LLAMA_DIR)
swift test
Scripts/package_app.sh       # build/Verdict.app, ad-hoc signed (APP_IDENTITY=... for a real identity)
open build/Verdict.app
```

`build_server.sh` builds one static binary that links only macOS system libraries, and fails if it does not.

The llama.cpp source is branch `decider-app` (commit `875a20096`) of a local clone. To recreate it, check out
branch `pplx-decider-v4-macaq` of https://github.com/vblanco20-1/llama.cpp (commit `a87069d5e`) and apply
`patches/0001-server-serve-decisions-on-v1-decisions-as-well-as-v1.patch` with `git am`.

## Use

```sh
curl http://127.0.0.1:8012/v1/decisions -H 'Content-Type: application/json' -d '{
  "state": "The battery stopped charging after two weeks.",
  "questions": {"defect": {"type": "noul", "instructions": "Does the review report a product defect?"}}
}'
```

`/v1/systemone` answers the same requests. The menu shows the server state, sets the port, restarts the
server, and opens the config file, the model files and the server log.

## Files

| Path | Contents |
|---|---|
| `~/Library/Application Support/Verdict/config.json` | port, model and projector paths, context and batch sizes. Restart Server rereads it. |
| `~/Library/Logs/Verdict/server.log` | llama-server output |

The server binds to `127.0.0.1` only. A port that is already in use is reported, never taken over.

## Not yet included

- `locate` questions: the server accepts only `choice`, `noul` and `score`, and answers `locate` with HTTP 400
- Downloading the model on first launch
- Launch at login
- Restarting the server after a crash: Verdict reports it and waits for Restart Server

## Measured (M5 Max, Q8_0)

| Request | Time |
|---|---|
| One short text question | ~45 ms |
| One 256 px image, 4-option choice | ~0.6 s |
| One 26K-token state | ~19.7 s |

The server uses about 11 GB of memory with the default 32K batch.

© 2026 PyModel LLC. Third-party licenses: [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES).
