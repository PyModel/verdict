# Verdict reference

[Quickstart](README.md#quickstart) · [Example request](README.md#usage)

## Requirements

- A Mac with Apple silicon (M1 or later) and macOS 14 or later
- **Decider Flash v1.3 (Q8_0):** ~6 GB disk, ≥16 GB unified memory recommended (≥8 GB with `q8_0` KV cache)
- **Decider 27B v1.3 (Q4_K_M):** ~17.7 GB disk, ≥32 GB unified memory recommended (≥24 GB with `q8_0` KV cache)
- **Decider 27B v1.3 (Q8_0):** ~29.5 GB disk, ≥64 GB unified memory recommended (≥48 GB with `q8_0` KV cache)
- **Clef 2 (Q4_K_M):** ~34 GB disk (including 11 GB lazy-loaded PLE table), ≥48 GB unified memory recommended (≥36 GB minimum)
- **Clef 2 (Q8_0):** ~50 GB disk (including 11 GB lazy-loaded PLE table), ≥64 GB unified memory

## Install

Download `Verdict-<version>.dmg` from the [latest release](https://github.com/PyModel/verdict/releases/latest), check
it against the `.sha256` file next to it, open it, and drag `Verdict.app` to `Applications`. Release builds are signed
with the PyModel LLC Developer ID and notarized by Apple, so they open without a Gatekeeper warning.

Verdict opens **Overview** on first launch or when the configured model is missing. Choose a model, then select **Download and Start** for Flash or Clef 2 Q4, or use files already on disk. Once the server is ready, Overview shows a green confirmation. Select **Connect to Agent** to open the **Connect an Agent** sidebar tab. Overview then shows usage, even before the first request. Opening the tab does not record a request. A successful request from a recognized agent also dismisses the guide; clearing history does not reset setup. **Skip setup** hides the guide without clearing usage or cancelling a download. Choose **Resume setup** in Overview to return. Setup checks the configured model’s folder, `~/models/gguf/`, and its immediate subfolders for complete Decider or Clef 2 model/projector pairs. Detected files are used in place and checked before activation. New Flash downloads go in
`~/models/gguf/pplx-decider-flash-v1.3-GGUF/`:

| File | Size | Purpose |
|---|---|---|
| `pplx-decider-flash-v1.3-Q8_0.gguf` | 5.2 GB | the model |
| `mmproj-pplx-decider-flash-v1.3-BF16.gguf` | 0.7 GB | vision projector (without it, text only) |

Both come from [py-model/pplx-decider-flash-v1.3-GGUF](https://huggingface.co/py-model/pplx-decider-flash-v1.3-GGUF),
pinned to commit `044f697`. That repository is an unchanged mirror of
[vblanco/pplx-decider-flash-v1.3-GGUF](https://huggingface.co/vblanco/pplx-decider-flash-v1.3-GGUF), the community
conversion of [perplexity-ai/pplx-decider-flash-v1.3](https://huggingface.co/perplexity-ai/pplx-decider-flash-v1.3). A file is moved into place only after its size and SHA-256 match. A failed or cancelled
download leaves no partial file; files already checked are kept, and **Download and Start** fetches the rest.

The Hugging Face token is optional. Add or remove it on the **Model** page without starting a download. A [read token](https://huggingface.co/settings/tokens) raises the rate
limits. Verdict keeps it in your login keychain and sends it only to `huggingface.co`, never to the CDN that serves
the files. **Model…** in the menu opens the window again.

### Download Clef 2 Q4

To install Clef 2 Q4 manually, download the weights and vision projector from
[py-model/clef-2-GGUF](https://huggingface.co/py-model/clef-2-GGUF) with the
[Hugging Face CLI](https://huggingface.co/docs/huggingface_hub/en/guides/cli).
Allow 34 GB for both files plus free space for installation. Keep both filenames unchanged, even for text-only use.

```sh
MODEL_DIR="$HOME/models/gguf/clef-2-GGUF"
hf download py-model/clef-2-GGUF \
  clef-2-Q4_K_M.gguf mmproj-clef-2-BF16.gguf SHA256SUMS \
  --local-dir "$MODEL_DIR"
(cd "$MODEL_DIR" && shasum -a 256 -c SHA256SUMS)
```

1. Check that both files report `OK`. Select **Check for Files** in model setup if the files do not appear. In older builds, quit and reopen Verdict.
2. On **Model** or **Overview**, select **Clef 2 (Q4_K_M)**. Click **Use Clef 2 Q4_K_M** or **Start Verdict**.
3. Wait for **Ready**. For [verdict-mcp](https://github.com/PyModel/verdict-mcp), set
   `JEV_API_BASE_URL` to `http://127.0.0.1:8012/v1/decisions` using the port in the menu.
   Leave `VERDICT_MCP_DECISION_MODE` unset. The response reports `model` as `clef-2` and omits `mode`.

## Build from source

Install Xcode 26 or later (Swift 6.2+), CMake and Git. Packaging uses Xcode to register the Shortcuts action.
Run the server build again after updating the patches.

```sh
git clone https://github.com/PyModel/verdict.git && cd verdict
Scripts/build_server.sh      # fetches and builds llama-server
Scripts/test.sh              # the whole suite, as ci runs it
Scripts/package_app.sh       # creates build/Verdict.app
open build/Verdict.app
```

`build_server.sh` fetches official [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp) at pinned commit
`9d6f04fa99` and applies the vendored MIT patches in [`patches/`](patches):

1. `pplx-decider-v4` protocol and MACaQ support (for both Flash v1.3 and 27B v1.3)
2. `/v1/decisions` route alias alongside `/v1/systemone`
3. non-causal ubatch sizing fix (`ggml-org/llama.cpp#32713`)
4. shared image feature caching across multi-question requests (`ggml-org/llama.cpp#31382`, all Apple silicon Macs)
5. Metal M5 NAX prefill and fast buffer startup optimizations (runtime-gated to M5+, with the M1–M4 path kept)
6. a request log for the dashboard: with `VERDICT_REQUEST_LOG` set, each decisions request appends one line to that file
7. the sleep state in `/health` (`"sleeping": true` while the idle model is unloaded)
8. isolated questions for Decider v1.3: `"mode": "isolated"` reads the state once for all the questions of a request
9. Clef 2 support: the joint decision head on the Qwen4Exp (Qwen4 MoE) backbone with stateless QSA sparse attention beyond 2,048 tokens, stateless PLE n-gram lookup, native Qwen4 tiktoken conversion, vision pixel limits and up to 32 images per request
10. Metal completion checks before readiness and scoring, with error responses for queued requests on compute failure

The script stamps `build/llama.cpp` with the pinned commit and a hash of the patches, and fetches a fresh patched
checkout whenever either changes. It builds one static arm64 binary targeting macOS 14+ and fails if the binary links
anything outside macOS system libraries or lacks the patched `/v1/decisions` route, MACaQ support, isolated mode,
Clef 2 support or the Metal completion check. It rejects binaries that contain the Metal test harness.
To build from a llama.cpp checkout you already have, apply every patch in `patches/` to it and set `LLAMA_DIR`;
the script checks that the patches are applied, never changes that checkout's sources, and builds into its `build-verdict` folder.
After changing the patches, run `python3 -I Scripts/check_isolated_mode.py http://127.0.0.1:<port>` against a server
running Decider v1.3. It checks single-question agreement and multi-question drift.
For Clef 2, run `python3 -I Scripts/check_clef2.py http://127.0.0.1:8012` with the projector and default slot and batch settings.
Use the server’s actual port. This checks joint scoring, sparse attention, the image limit, and recovery after oversized requests.

The build also tests queue shutdown. To test Metal failures with local Flash weights, run these commands after the build.
The test server uses a separate executable. It injects command buffer errors during real inference on the loopback interface.

```sh
cmake --build build/llama.cpp/build-verdict --target verdict-fault-server
python3 -I Scripts/test_server_recovery.py build/llama.cpp/build-verdict/bin/verdict-fault-server \
  ~/models/gguf/pplx-decider-flash-v1.3-GGUF/pplx-decider-flash-v1.3-Q8_0.gguf
```

To build the local Clef 2 files, use the patched checkout from `Scripts/build_server.sh` and the pinned
[Cloudflare/clef-2 snapshot](https://huggingface.co/Cloudflare/clef-2/tree/0fe0dd34811ce7402715d7f37ea48ae3147394df).
Allow space for the source weights (about 114 GB), the BF16 export, and the quantized output.
Use the Hugging Face CLI and a Python environment with the converter dependencies, including PyTorch,
transformers 5.27 and `xgrammar`. The converter reads `tiktoken.model` and `tokenizer_config.json` directly.
It does not import the checkpoint's tokenizer code. Start in the Verdict repository root.

```sh
cd build/llama.cpp
cmake --build build-verdict --target llama-quantize
hf download Cloudflare/clef-2 --revision 0fe0dd34811ce7402715d7f37ea48ae3147394df --local-dir "$HOME/models/hf/Cloudflare/clef-2"
python3 convert_hf_to_gguf.py "$HOME/models/hf/Cloudflare/clef-2" --outfile clef-2-BF16.gguf --outtype bf16 --model-name "Clef-2"
python3 convert_hf_to_gguf.py "$HOME/models/hf/Cloudflare/clef-2" --mmproj --outfile mmproj-clef-2-BF16.gguf --outtype bf16 --model-name "Clef-2"
build-verdict/bin/llama-quantize --pure \
  --tensor-type per_layer_token_embd.weight=iq4_nl \
  --tensor-type token_embd.weight=q8_0 \
  --tensor-type '^output.weight=q8_0' \
  --tensor-type attn_=q8_0 \
  --tensor-type shexp=q8_0 \
  --tensor-type hc_=bf16 \
  --tensor-type ssm_beta_alpha=bf16 \
  --tensor-type ssm_=q8_0 \
  --tensor-type ple_conv1d=bf16 \
  --tensor-type ple_=q8_0 \
  --tensor-type '^dec\.blk\.=bf16' \
  --tensor-type '^decision\.=bf16' \
  clef-2-BF16.gguf clef-2-Q4_K_M.gguf Q4_K_M
```

Replace `Q4_K_M` with `Q8_0` for `clef-2-Q8_0.gguf`. Put `clef-2-Q4_K_M.gguf` (or `clef-2-Q8_0.gguf`) and
`mmproj-clef-2-BF16.gguf` in `~/models/gguf/clef-2-GGUF/`, then choose Clef 2 on the Model page. Setup checks the
files against the sizes and SHA-256 values pinned in the app, so use this checkout's conversion: other builds of the
same weights can produce different bytes.

`package_app.sh` signs the app ad hoc. To sign with a Developer ID, set `APP_IDENTITY="Developer ID Application: …"`,
which also turns on the hardened runtime. `Scripts/make_dmg.sh build/Verdict.app build/Verdict.dmg` wraps the app in a
disk image, signed with the same identity, and `Scripts/notarize.sh build/Verdict.dmg` notarizes and staples it.
The disk image carries the app icon and a drag-to-Applications window, built with
[dmgbuild](https://github.com/dmgbuild/dmgbuild): install it with
`python3 -m pip install --require-hashes -r Scripts/dmg/requirements.txt` (Python 3.11 or later). The window background is drawn in
`Scripts/dmg/background.svg`; after editing it, run `Scripts/dmg/render_background.sh`.

## Use the Mac app

Open **Decide** (⌘4) to ask questions about your own content. **Gate**, **Screen** and **Verify** keep their separate drafts.

1. Paste text or drop files on **Files**. Text and PDFs add words to the editor. PNGs and JPEGs attach as images.
2. Use **Single** or **Multiple** to write up to eight questions. **Templates → Save Questions** stores only questions and answer labels on this Mac.
3. Select **Run Decision** (⌘↩). Review the probabilities before acting.
4. Open **Decision Tools** to [run a batch](BATCH.md), export the last response as JSON or copy the current request as curl, Python or TypeScript.

Copied requests include your input and images. When sign-in is on, set `VERDICT_TOKEN` in your shell. Verdict keeps the token out of the copied code.

**Keep Result Until Quit** keeps up to five drafts and answers in memory per window. **Restore a Result** replaces that mode’s draft without sending it. Choose **Clear Kept Results** to empty this list.

### Files and text recognition

Use UTF-8 text or a PDF up to 25 MiB and 50 pages. The editor accepts up to 1 MiB of imported text in total. Verdict uses Apple Vision on scanned pages that have no text.

Choose **Import → Read Text from Images** to extract words without a vision projector. For direct attachments, use PNG or JPEG files up to 12 MiB and 40 megapixels each. The app accepts 32 images and 32 MiB of prepared images per request. Large requests can exceed the model’s limit.

### Mac shortcuts

- Open **Decisions → Quick Decision** for a separate draft. Enable the global ⌃⌥⌘D shortcut in **Settings → General**.
- Select text and choose **Services → Decide with Verdict** or **Share → Verdict**. Confirm **Open in Verdict** in the share window. Review the draft before running it.
- In Finder, choose **Open With → Verdict** for supported files. If the service is hidden, enable it in **System Settings → Keyboard → Keyboard Shortcuts → Services**.
- In Shortcuts, add **Ask Verdict**. Supply text and a yes or no question while a model is ready. Read the probability of yes from `answers.q1.noul` in the JSON result.
- To make a Finder Quick Action, create a shortcut that receives text files from Finder. Add **Get Text from Input**, **Ask Verdict** and **Show Result**. Enable **Use as Quick Action** and select **Finder**.

### Model and connection checks

**Model** shows memory pressure, server memory and idle unloading. The model picker suggests a fit using installed memory, disk space and local files. You choose when to switch.

**Agents → Test Connection** sends a sample question to Verdict. Check the connection from your agent separately.

## How Verdict answers questions

The response holds one probability distribution per question. `/v1/systemone` answers the same requests.

Clef 2 scores all questions together in one pass. Omit `mode` for Clef 2. Its response omits the `mode` field.

By default Decider answers each question in its own sequence of the state and that question (`"mode": "separate"`), the
computation Decider's published scores were measured with, so an answer never depends on the other questions. Add
`"mode": "isolated"` to read the state once for all the questions of a request, as Decider's own `mode="isolated"`: each
question attends only to the state and to itself, but the state attends to every question, so an answer can shift
slightly with the set of questions asked (the model card reports 1.5–2.2% of top answers). On a 37-question test set,
Flash's isolated answers here stay as close to Decider's reference implementation of isolated mode as its separate
answers do to the reference separate mode (largest probability gap 0.013 vs 0.018, all top answers equal). It pays off when a request
asks many questions about a long state: 16 questions about a 6,100-token page take 1.8 s instead of 24.0 s with Flash
on an M5 Max (see [Performance](#performance)). For a single question, separate mode is faster. The response's `mode` says which mode answered; requests with images always use separate mode, and
`usage.input_tokens` counts the tokens the model read.

The Decisions API accepts up to 32 images as data URLs in the `images` array next to `state`. They must fit the context.
The API and the app both require the vision projector for direct image input.
The separate `input_audio` loader keeps its eight-file limit. Clef 2 supports text and images.

### Use with AI agents

Any client of the Decisions API can use Verdict. To point a client at Verdict, set its base URL to
`http://127.0.0.1:<port>/v1/decisions`. No API key is needed while network access is off.

### Use from another Mac

1. On the Mac that runs the model, open the Verdict menu and turn on **Allow Network Access**. Verdict restarts the
   server on `0.0.0.0`. Then pick how clients sign in:
   - **None** (default): no sign-in. Every app on this Mac and anyone on your network can use the model.
   - **API Key**: Verdict creates a random key in `~/Library/Application Support/Verdict/api-key`.
   - **Password**: you set your own, at least 8 characters with no spaces. It is kept in `network-password` next to
     the key. The server stays stopped until a password is set.

   The key and password files are readable only by you.
2. If macOS asks whether `llama-server` may accept incoming connections, choose **Allow**. If the firewall is on and
   no prompt appears, allow it under **System Settings › Network › Firewall › Options**.
3. Choose **Copy Network URL**, plus **Copy API Key** or your password if you set one, and give them to the client.
   Clients send the key or password as `Authorization: Bearer <key>`. For [verdict-mcp](https://github.com/PyModel/verdict-mcp), set
   `JEV_API_BASE_URL=http://<host>.local:<port>/v1/systemone` and, with a key or password, `JEV_API_KEY=<key>`.

While network access is on with a key or password, every client needs it, including ones on the same Mac; `/health`
stays open. Requests
travel as plain HTTP, so use it on a network you trust, or over a VPN such as Tailscale.

## Configuration

Settings live in `~/Library/Application Support/Verdict/config.json`, which Verdict creates on first launch. To apply
edits, choose **Restart Server** from the menu.

| Key | Default | Meaning |
|---|---|---|
| `port` | `8012` | port to serve on; also set from the menu |
| `shareOnNetwork` | `false` | serve on `0.0.0.0` instead of `127.0.0.1`; also set from the menu |
| `networkAuth` | `none` | sign-in while sharing: `none`, `apiKey` or `password`; also set from the menu |
| `modelPath` | `~/models/gguf/pplx-decider-flash-v1.3-GGUF/pplx-decider-flash-v1.3-Q8_0.gguf` | model file |
| `mmprojPath` | the BF16 projector next to it | vision projector; `null` for text only |
| `modelAlias` | `pplx-decider-flash-v1.3` | the `model` name reported in responses |
| `contextSize` | `65536` | total context, shared by the slots |
| `parallelSlots` | `2` | requests served at once |
| `batchSize` | `32768` | batch size; a request is read in one pass, so it holds at most the smaller of `batchSize` and `contextSize / parallelSlots` tokens (the Model page shows this as tokens per request) |
| `kvCacheType` | `f16` | KV cache type (`f16`, `q8_0`, `q4_0`); `f16` is fastest on M5, `q8_0` reduces RAM. A config without it loads as `f16` |
| `runtimeTuning` | `automatic` | `manual` keeps `contextSize`, `parallelSlots` and `batchSize` as written |
| `outOfMemoryRuntime` | absent | the `modelPath` and runtime `sizes` that failed to load before an automatic reduction |
| `idleSleepMinutes` | `15` | minutes without requests before the server unloads the model to free memory; the next request loads it again (about a second for Flash). `0` keeps it loaded. Also set in Settings › General › Model › Unload when idle. Configs from earlier versions get `15` too |

The table shows Flash defaults for Macs with at least 24 GiB. Verdict chooses these settings when it creates the config
or switches models. Flash uses the following tiers.

| Physical memory | Context | Slots | Batch | KV cache | Tokens per request |
|---|---:|---:|---:|---|---:|
| Below 16 GiB | 16,384 | 1 | 16,384 | `q8_0` | 16,384 |
| 16 GiB to below 24 GiB | 32,768 | 2 | 16,384 | `q8_0` | 16,384 |
| 24 GiB and above | 65,536 | 2 | 32,768 | `f16` | 32,768 |

27B Q4_K_M uses `16384`, `1`, `16384` and `q8_0` under 48 GB, and
`32768`, `2`, `16384` and `f16` under 96 GB. 27B Q8_0 uses `16384`, `1`, `16384` and `q8_0` under 64 GB, and `32768`,
`1`, `32768` and `f16` under 96 GB. With 96 GB or more, both 27B models use `131072`, `2`, `65536` and `f16`, so each
request can hold 65,536 tokens; the model was trained for 262,144. Clef 2 has no KV cache and reads each request in one
slot: Q4_K_M uses `16384`, `1`, `16384` and `f16` under 64 GB, and `32768`, `1`, `32768` and `f16` from 64 GB; Q8_0
uses `16384`, `1`, `16384` and `f16` under 96 GB, and `32768`, `1`, `32768` and `f16` from 96 GB.

Each time Verdict loads `config.json`, it moves `contextSize`, `parallelSlots` and `batchSize` to the values for the
configured model and this Mac, as long as the three still match a combination Verdict itself chose, now or in an
earlier version. Values you set by hand are kept, and the Model page then offers Use Recommended. Set
`runtimeTuning` to `manual` to keep the values even when they match. `kvCacheType` is set only when you choose a
model or pick it on the Model page. Automatic migration and recovery keep the existing KV cache type.

### GPU failure recovery

The server uses the same exit codes for Decider and Clef 2. The Verdict app manages retries and settings.

| Exit | Cause | What the app does |
| --- | --- | --- |
| `75` | Metal confirms an out-of-memory error during startup testing | Check whether the model and settings qualify for a smaller tier. |
| `76` | Other startup compute failures, or a compute failure while serving or waking | Keep the same sizes and increase the delay between retries. |

For exit 75, Verdict saves the failed sizes and retries one tier lower only for a catalog model with
automatic tuning, recognized sizes and a smaller tier available. For a custom model, manual or unrecognized
sizes, or the lowest tier, Verdict stops without saving a new limit.

Before saving automatic changes, Verdict checks that the stored configuration still matches the copy it loaded.
If it detects an edit, it reloads the settings instead of overwriting the edit. Verdict writes the file atomically.
Automatic recovery preserves your KV cache choice.

**Use Recommended** respects the failed size limit for the current model path. Changing the path clears that limit.
To retry the original recommendation, remove `outOfMemoryRuntime` from `config.json` and choose **Restart Server**.

After three automatic restarts, another rapid exit 76 stops the server. A brief ready state between these failures
does not reset the count. The following events reset the shared count, so mixed failures can lead to more restarts.

- The server exits with code 76 after at least 60 seconds of readiness.
- A ready server exits with a code other than 75 or 76.
- Verdict starts the server afresh or calls restart, including after an automatic size reduction for exit 75.

A failed decision returns an error without scores. Resubmit it after recovery.

**Standalone server** — When you run `llama-server` directly, the app does not change settings or restart the process.
For exit 75, reduce the context and batch sizes together or use a smaller model. For exit 76, check the Terminal log before restarting.

### App logs

The server log is `~/Library/Logs/Verdict/server.log`. Past 10 MB it moves to `server.log.1` when the server starts.

Overview shows every request your agents send: which agent asked, when, whether it worked, how long it took and how
many tokens it used. Verdict keeps these records in `~/Library/Logs/Verdict/requests.jsonl` (5 MB, then one older
file) and never saves prompts or answers. Agents are named by an `X-Verdict-Client` header or, without one, by their
`User-Agent`. The Overview toolbar’s **Usage History** menu lets you export all loaded request metadata as JSON
or clear usage for every agent and date on this Mac. Neither action uses the chart filters. Clearing requires
confirmation, leaves the server log alone, and does not stop new requests from being recorded.

## Performance

Measured on an Apple M5 Max (128 GB unified memory) with the bundled `llama-server` (vs the previous engine):

| Model | Warm startup | 3 short questions (~300 tok) | 512 px image, 4 questions | 2 × 5K-token questions (~10K tok) | 20K-token state |
|---|---|---|---|---|---|
| Flash v1.3 (`Q8_0`) | 1.6 s | 0.16 s | 0.46 s (1.23×) | 1.87 s (1.58×) | 6.44 s (1.70×) |
| 27B v1.3 (`Q4_K_M`) | 3.7 s | 0.80 s | 2.61 s (`q8_0` KV) – 2.99 s | 11.61 s (2.05×) | — |
| 27B v1.3 (`Q8_0`) | 3.6 s | 0.74 s (1.19×) | 3.16 s (1.23×) | 11.95 s (2.24×) | — |

Decider matched 9/9 top answers for 27B against BF16 and 10/10 for Flash against its baseline.

**Clef 2** ran on the same M5 Max with 40 layers, one slot and a 32,768-token batch. The table shows one run.
Startup measures time to server readiness. File caching and concurrent disk activity affect startup.

| Model | Startup | 3 questions (300 tokens) | 512 px image, 2 questions | 8,828 tokens | 11,559 tokens |
|---|---|---|---|---|---|
| Q4_K_M | 7.84 s | 0.17 s | 0.34 s | 3.62 s | 5.80 s |
| Q8_0 | 16.74 s | 0.19 s | 0.34 s | 4.33 s | 5.81 s |

Both variants matched all 21 BF16 top answers across 10 text, JSON, long-context and image cases at both batch sizes.
The largest absolute probability differences were 0.0681 for Q4_K_M and 0.0547 for Q8_0. This measures agreement on
these cases. It does not establish general accuracy. Q4_K_M also matched 21/21 with M5 tensor kernels disabled
(`GGML_METAL_TENSOR_DISABLE=1`) at 16,384 tokens. We have not tested M1–M4 hardware.

The server reserved about 5.0 GiB for CPU and Metal compute buffers at 16,384 tokens and 10.8 GiB at 32,768.
The largest post-request resident memory samples in the table run were 21.73 GiB for Q4_K_M and 31.64 GiB for Q8_0.
These samples exclude transient peaks. The memory recommendations allow for lazy weight loading, vision and macOS.
They are estimates based on the 128 GB Mac.

**Decision modes.** Flash v1.3 (`Q8_0`) asked yes/no questions about the original README (about 6,100 tokens). Each cell is the
median of 3 runs after one warm-up, on an otherwise idle server built at commit `a413183` (2026-12-02). Reproduce with
`python3 -I Scripts/bench_decision_modes.py http://127.0.0.1:<port> 3`.

| Questions | Separate | Isolated | Speedup | Tokens read (separate / isolated) | Largest probability gap | Top answers that differ |
|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1.20 s | 1.67 s | 0.7× | 6,133 / 6,133 | 0.000 | 0 of 1 |
| 4 | 6.62 s | 1.63 s | 4.1× | 24,533 / 6,203 | 0.015 | 0 of 4 |
| 16 | 23.97 s | 1.81 s | 13.3× | 98,123 / 6,473 | 0.018 | 0 of 16 |
| 64 | 97.15 s | 2.57 s | 37.7× | 392,732 / 7,802 | 0.022 | 0 of 64 |

## Limitations

- Clef 2 reads a prompt in one batch of at most `batchSize` tokens (16,384 or 32,768 at the defaults Verdict chooses)
  and rejects longer prompts with an input-too-long error. Raise `contextSize` and `batchSize` in `config.json` for
  longer inputs.
- `locate` questions are not supported yet; the server answers them with HTTP 400.
- To start Verdict at login, enable **Open Verdict at login** in **Settings → General**.
- After a fourth crash in a row, Verdict reports it and waits for **Restart Server**.

## Project layout

| Path | Contents |
|---|---|
| `Sources/VerdictDomain` | pure entities, value types, policies and port protocols (no OS, network or UI dependencies) |
| `Sources/VerdictApplication` | use cases and observable feature controllers (`ServerSupervisor`, `ModelDownloader`, `ModelOnboardingModel`, `DashboardModel`, `IssueReporter`, `UsageModel`, `ServerLogModel`) depending only on `VerdictDomain` |
| `Sources/VerdictInfrastructure` | concrete macOS, POSIX, `URLSession`, filesystem, Keychain and `llama-server` adapters implementing `VerdictDomain` ports |
| `Sources/Verdict` | SwiftUI menu bar app, feature views, `DesktopServices` and `AppContainer` composition root |
| `Tests/VerdictDomainTests` | pure unit tests for domain rules and parsers |
| `Tests/VerdictApplicationTests` | fast unit tests for application controllers using in-memory fakes |
| `Tests/VerdictInfrastructureTests` | seam tests for OS, filesystem, process, socket and HTTP adapters |
| `Scripts` | server build, binary check, app packaging, disk image, notarization and the comment check |
| `patches` | MIT patches applied to upstream llama.cpp |
| `.github` | CI, release automation and Dependabot |
| `edge` | the `verdict-edge` Cloudflare Worker behind `verdict.pymodel.com`: update feed, `/download` (latest disk image), a count of Download clicks on the website, not of app updates (`/v1/stats`), crash reports, `npm test` and `npm run deploy` |

## Development

Every pull request runs the `ci` check: Conventional Commit title, shellcheck, no comments, `swift build` and
`swift test` with warnings as errors, and a llama-server build. The server build is cached until `Scripts/build_server.sh` or
`patches/` changes. Run `Scripts/check.sh` before you open one: it runs the same checks from the same script, and
leaves the title, the server build and the packaged app to `ci`. It needs Xcode, shellcheck, Python 3.10+ and Node.js 24.
Dependabot proposes GitHub Actions updates weekly, two weeks after each release.

Releases are automatic. Each push to `main` updates a release pull request, written by
[release-please](https://github.com/googleapis/release-please) from the Conventional Commit subjects. Every release
bumps the minor version: 0.1.0, then 0.2.0, then 0.3.0. Merging that pull request tags the version, creates the
GitHub release, and attaches `Verdict-<version>.dmg`, signed with the PyModel LLC Developer ID, notarized and stapled,
with its SHA-256. The version lives in `version.txt`; the build number is the commit count. Running the release
workflow by hand builds, signs and notarizes a dry-run disk image without publishing it. Each release also signs
`appcast.xml` with the Sparkle key and waits until `https://verdict.pymodel.com/appcast.xml` offers the new version,
so installed copies update on their next daily check. Changes under `edge/` are tested in `ci` and deployed to
`verdict.pymodel.com` by the `edge` workflow when they reach `main`. The website at `verdict.pymodel.com` lives in
`PyModel/verdict-site`; its Worker owns the domain and passes `/appcast.xml`, `/download` and `/v1/*` to `verdict-edge`.

The code carries no comments: names, types and tests say what it does. `Scripts/check_comments.sh` fails the `ci`
check on any comment in Swift, shell or workflow files, except SwiftPM's tools-version line, shebangs and the version
tags on pinned actions. Run `Scripts/install-hooks.sh` once per clone to get the same check as a pre-commit hook on staged
files.

Run `VERDICT_NETWORK_TESTS=1 swift test` to include a test that downloads two small files from Hugging Face.
