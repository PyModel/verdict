# Verdict

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)](#requirements)
[![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white)](Package.swift)
[![Apple silicon](https://img.shields.io/badge/Apple%20silicon-required-555555)](#requirements)
[![llama.cpp](https://img.shields.io/badge/runtime-llama.cpp-1f6feb)](https://github.com/ggml-org/llama.cpp)

Verdict is a macOS menu bar app that runs the Decider Flash v1.3 decision model on your Mac and serves the Decisions
API on `http://127.0.0.1:<port>/v1/decisions`. Nothing leaves the machine: the server binds to the loopback address
only.

> [!NOTE]
> Verdict is an independent project. It is not made by, endorsed by or affiliated with Perplexity AI. "Decider" refers
> to Perplexity's openly licensed model of that name, which Verdict runs but does not include.

## Features

- **Decider v1.3 support.** Bundles a llama.cpp server with the protocol v4 changes that v1.3 needs: non-causal
  attention in the full-attention layers and chunked readouts. Stock llama.cpp and Decider.app 0.1.0 do not support v1.3.
- **Text and images.** `choice`, `score` and `noul` questions over text, images, or both.
- **Menu bar control.** Server status, port, restart, and quick access to the config file, the model files and the
  log. No Dock icon.
- **One self-contained binary.** The bundled `llama-server` links only macOS system libraries, so the app runs on a
  Mac without Homebrew.
- **Careful process handling.** Verdict never takes over a busy port, reports a crashed server instead of hiding it,
  and stops the server when it quits.

## Requirements

- A Mac with Apple silicon and macOS 14 or later
- About 6 GB of disk space for the model, and about 11 GB of free memory while serving
- The model files, downloaded separately to `~/models/gguf/pplx-decider-flash-v1.3-GGUF/`:

  | File | Size | Purpose |
  |---|---|---|
  | `pplx-decider-flash-v1.3-Q8_0.gguf` | 5.2 GB | the model |
  | `mmproj-pplx-decider-flash-v1.3-BF16.gguf` | 0.7 GB | vision projector, optional (without it, text only) |

  Both come from [vblanco/pplx-decider-flash-v1.3-GGUF](https://huggingface.co/vblanco/pplx-decider-flash-v1.3-GGUF), a
  community conversion of [perplexity-ai/pplx-decider-flash-v1.3](https://huggingface.co/perplexity-ai/pplx-decider-flash-v1.3):

  ```sh
  hf download vblanco/pplx-decider-flash-v1.3-GGUF \
    pplx-decider-flash-v1.3-Q8_0.gguf mmproj-pplx-decider-flash-v1.3-BF16.gguf \
    --local-dir ~/models/gguf/pplx-decider-flash-v1.3-GGUF
  ```

## Build from source

You need Xcode 26 or its command line tools (Swift 6.2), CMake and Git.

```sh
git clone https://github.com/PyModel/verdict.git && cd verdict
Scripts/build_server.sh      # fetches and builds llama-server
swift test
Scripts/package_app.sh       # creates build/Verdict.app
open build/Verdict.app
```

`build_server.sh` fetches llama.cpp from branch `pplx-decider-v4-macaq` of
[vblanco20-1/llama.cpp](https://github.com/vblanco20-1/llama.cpp), pinned to commit `a87069d5e`, and applies the
patch in [`patches/`](patches). The patch adds the `/v1/decisions` route. The script then builds one static binary
and fails if that binary links anything outside macOS. To build from a llama.cpp checkout you already have, set
`LLAMA_DIR`.

`package_app.sh` signs the app ad hoc. To sign with a Developer ID, set `APP_IDENTITY="Developer ID Application: …"`,
which also turns on the hardened runtime.

## Usage

Verdict starts the server when it launches. The menu bar icon shows whether the server is loading, ready or stopped.

```sh
curl http://127.0.0.1:8012/v1/decisions -H 'Content-Type: application/json' -d '{
  "state": "The battery stopped charging after two weeks.",
  "questions": {
    "defect":   {"type": "noul", "instructions": "Does the review report a product defect?"},
    "severity": {"type": "choice", "instructions": "How severe is the issue?",
                 "criteria": {"low": "Minor", "medium": "Noticeable", "high": "The product is unusable"}}
  }
}'
```

The response holds one probability distribution per question. `/v1/systemone` answers the same requests.

Images go in an `images` array of data URLs next to `state`. The vision projector must be present.

### Use with AI agents

Any client of the Decisions API can use Verdict. To point a client at Verdict, set its base URL to
`http://127.0.0.1:<port>/v1/decisions`. No API key is needed.

## Configuration

Settings live in `~/Library/Application Support/Verdict/config.json`, which Verdict creates on first launch. To apply
edits, choose **Restart Server** from the menu.

| Key | Default | Meaning |
|---|---|---|
| `port` | `8012` | port on `127.0.0.1`; also set from the menu |
| `modelPath` | `~/models/gguf/pplx-decider-flash-v1.3-GGUF/pplx-decider-flash-v1.3-Q8_0.gguf` | model file |
| `mmprojPath` | the BF16 projector next to it | vision projector; `null` for text only |
| `modelAlias` | `pplx-decider-flash-v1.3` | the `model` name reported in responses |
| `contextSize` | `65536` | total context, shared by the slots |
| `parallelSlots` | `2` | requests served at once |
| `batchSize` | `32768` | batch size; must hold the longest prompt, since a question is read in one pass |

The server log is `~/Library/Logs/Verdict/server.log`.

## Performance

Measured on an M5 Max with the Q8_0 model and the default settings:

| Request | Time |
|---|---|
| One short text question | ~45 ms |
| One 256 px image, four-option choice | ~0.6 s |
| One 26K-token state | ~19.7 s |

## Limitations

- `locate` questions are not supported yet; the server answers them with HTTP 400.
- The model is not downloaded for you yet.
- Verdict does not start at login.
- If the server crashes, Verdict reports it and waits for **Restart Server**.

## Project layout

| Path | Contents |
|---|---|
| `Sources/Verdict` | the SwiftUI menu bar app |
| `Sources/VerdictCore` | configuration, port probe and server supervisor |
| `Tests/VerdictCoreTests` | Swift Testing tests |
| `Scripts` | server build and app packaging |
| `patches` | changes applied to the llama.cpp fork |

## License

Verdict is released under the [MIT License](LICENSE). The bundled llama-server and its components keep their own
licenses, listed in [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES). The Decider model weights are licensed by Perplexity
AI under the Apache License 2.0 and are not part of this repository.

© 2026 PyModel LLC
