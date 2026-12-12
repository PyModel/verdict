# Clef 2 local integration

The catalog uses Cloudflare/clef-2 revision `0fe0dd34811ce7402715d7f37ea48ae3147394df`.
Both variants use the same BF16 projector and the `clef-2` alias. The model filename distinguishes them.
The app ships without weights. Flash remains the default.

## Acceptance

- [x] Build the pinned llama.cpp server with all nine patches. Check the packaged binary and local app signature.
- [x] Convert the model and projector. Check all three file lengths and SHA-256 hashes against the catalog.
- [x] Compare the real-weight slice with the Hugging Face joint head. All six token counts and top answers matched. The maximum probability difference was 0.00654.
- [x] Evaluate the 40-layer Q4_K_M and Q8_0 files against BF16. Both matched 21 of 21 top answers across ten cases at both batch sizes.
- [x] Check Q4_K_M with tensor kernels disabled. It matched all 21 top answers on the M5 Max. Memory recommendations are estimates for other Macs.
- [x] Check model selection, file verification, memory boundaries and the compact onboarding layout.
- [x] Verify Decider compatibility, long-context scoring, the 32-image limit and recovery after oversized requests with the bundled server.
- [x] Run `Scripts/test.sh`, ShellCheck, workflow checks, test wait checks, comment checks, release notes tests and edge tests.

## Findings

- F1. The converter and server now handle indexed attention, PLE convolution precision, FIM token types and vision bounds. The real-weight checks include long prompts and images.
- F2. A partial download token blocked a local start. Its validation error also survived a model switch. Both Clef 2 variants now pass the regression test.
- F3. Oversized decision requests returned HTTP 500. They now return HTTP 400. The next valid request succeeds at both batch sizes.
- F4. The performance table mixed different batch sizes and question counts. The README now identifies the workload and distinguishes sampled memory from peak usage.
- F5. ShellCheck reported SC2337 in the notarization preflight. The separate release fix reads entitlements before checking them and stops on read errors.
- F6. Flash now ignores a hidden partial token after setup detects its files. The regression test failed before the fix and passed after it.
- F7. The source size check now skips deleted files. A local test with an unstaged deletion still rejected a 1,001-line file.
- F8. The converter reads ranks and token metadata directly. All 11 tokenizer fields in the new vocabulary export matched BF16 and both quantized files byte for byte.
- F9. The image limit change also raised the input_audio limit. The loader now checks eight files for input_audio. Invalid media now returns HTTP 400.
- F10. The loader treated six user-defined Clef 2 markers as control tokens. With special parsing off they split into 31 tokens. The server check now requires IDs 248060 through 248065.

## Follow-up · Model setup

- [x] Verify the public Q4 pair and pin the catalog to its immutable revision. Keep Q8 local and Flash as the default.
- [x] Check native setup in Overview, onboarding and Change Model. Test missing, incomplete, cancelled and replaced files.
- [x] Render the actual scroll views at compact and full sizes. Verify the dev app with Clef 2 through MCP.
- [x] Verify the patched server check, run the full test gate and open a follow-up PR.
- [x] Preserve both banner and badge blocks and all original examples. Check five linked slides per README, diagrams, file links and the public PyModel profile.

- Q4 now uses the public revision `e48b373cdbf26e2e6fb7cfa4b3345d88b3fb6238`. Both file sizes, SHA-256 values and GGUF headers matched.
- Regression checks passed for cancellation, missing files and stale errors after a rescan. Verified the model picker in the Mac app and ran a local Clef 2 request through Verdict MCP.
- The server check reverses overlapping patches in a temporary copy. It accepted the complete source tree and rejected a missing patch and a changed file.
- `VERDICT_NETWORK_TESTS=1 Scripts/test.sh` passed all four suites. The interactive Keychain test stayed off.
- Checked both README headers, examples, diagrams, local links and ten slides. The public PyModel profile renders all five Verdict slides at desktop and phone widths.
- PR #70 review. Setup now lists the actions for detected models. With a temporary directory inside a checkout, the old patch check let a missing health patch reach CMake. An independent Git snapshot rejected the missing patch and a modified file. The complete nine-patch build passed in the same directory.

## Debug package reuse

- [x] Match the Swift test flags in debug builds. Keep release flags and the macOS deployment target.
- [x] Test both Swift commands and their failure paths. Check the previous platform flag fix.
- [x] Compare three warm package and test cycles per version against `77dcf72`. Verify signed bundles and source invalidation.

- `python3 -I -B Scripts/test_package_app.py` checks 12 cases. Before `f884b56`, all missed the platform flags. On `77dcf72`, only four debug cases failed.
- Both commands read the same flags. Only debug adds `-warnings-as-errors`. Each simulated failure kept the previous app. A real Swift warning also stopped packaging before replacing the signed executable.
- On Swift 6.4.2, the median warm cycle fell from 22.533 s to 10.474 s. Each step changed 123 of 323 object files before and zero after. All six signed bundles targeted macOS 14.0 with SDK 27.2.

## Decision tools

- [x] D1 Add Decide, reusable question templates, opt-in replay, runnable code and JSON export. Preserve Gate, Screen and Verify.
- [x] D2 Import text, PDF and images with OCR, drop support and bounded attachment preparation.
- [x] D3 Add CSV and JSONL batch runs, resumable jobs, evaluation and model comparisons.
- [x] D4 Surface memory fit, disk needs, context, idle unloading and a connection check.
- [x] D5 Support native Mac automation, Services, Finder, sharing and a keyboard shortcut.
- [x] D6 Supply and verify Python and TypeScript clients.
- [x] D7 Assess additional model candidates against the local decision contract before enabling them.
- [x] D8 Verify the combined app, tests, packaging and documentation before review.

Local verification on the 0.14.0 base

- D1–D6. Network-enabled Swift suite passed 297 tests with the live Keychain test skipped. Checked 54 renders, debug signing, bundle metadata, server linkage, SDKs, OCR and generated requests. Interactive system menus and keyboard activation still need an installed-app check.
- D3. Flash Q8 and Clef 2 Q4 each matched six labels across five languages. This checks batch comparison and routing only.
- D7. Only Flash and Clef 2 had compatible local weights. The LFM and audio paths need matching decision weights. The paired image and text scorer cannot take arbitrary questions. No equivalent MLX weights were available. Require reference agreement, measured memory and latency, and failure tests before adding smaller, audio, custom or MLX models.
- D8. Rebuilt the patched server before validating Clef 2. Checked 32 images, rejection of 33, the eight-audio limit, long context and marker handling. Track remote checks on the pull request.
- R1–R6. Confirmed six review findings. Regression cases failed before the scanner, Python reply and file-count fixes. All passed after the fixes. Shared the pending file selection with the toolbar to block replay until import ends. Clarified the Node engine range and Clef 2 mode handling.
- Packaging. The original Swift protocol list option failed under Xcode 26.6. The protocol file option passed CI there and local Xcode 27 packaging.

## Evaluation startup

- [x] Overlap model SHA-256 with server startup. Finish hashing before the first warm-up request. Keep the final file identity checks and stop the server on read errors.
- [x] Compare Flash Q8 with the default suite on `d17c706`. All 48 probability samples, metrics, file hashes and the suite hash matched. The two runs took 10.09 s and 6.53 s under varying load. These times include startup and hashing.
- [x] All 15 evaluator tests passed, including a failed read after server startup.

## Model evaluation

- [x] E1 Reuse labeled reviews from five languages in Batch Decisions. Include document and image cases in the command-line run.
- [x] E2 Pin the server, weights, projector, request suite and mode in each report. Reject incomplete or mismatched comparisons.
- [x] E3 Compare Flash Q8 and both Clef 2 quants on the same Mac. Separate threshold flips, probability error, time and memory.
- [x] E4 Exercise failure paths, run the project checks and document the evidence needed before a catalog change.

Local checks on Apple M5 Max with 128 GB, macOS 27.2.1, one slot and 8,192 tokens. One warm-up and three timed rounds per model. All 16 answers matched. No threshold crossings.

| Model and mode | Brier score | Median request | Peak server RSS |
| --- | ---: | ---: | ---: |
| Flash Q8 separate | 0.0003242 | 57.3 ms | 6.01 GiB |
| Flash Q8 isolated | 0.0003239 | 61.2 ms | 6.01 GiB |
| Clef 2 Q4 joint | 0.0018098 | 129.2 ms | 21.30 GiB |
| Clef 2 Q8 joint | 0.0015555 | 152.3 ms | 36.30 GiB |

- E1–E3. Verified all model and projector hashes against the catalog. The Swift batch parser read all ten reviews. RSS excludes some Metal allocations. These short cases cannot establish overall accuracy or hardware requirements.
- E4. Fixed a failing test for inconsistent effective modes. A real Flash run with joint mode stopped cleanly without writing a report. All ten evaluation tests and local lint checks passed. The network-enabled Swift suite passed with the live Keychain test skipped.
- Next, require reference scores and independent examples before enabling another model. No catalog changes in this step.

## Independent model checks

- [x] H1 Run a separate set of labeled JSONL examples with a custom yes or no question. Keep the original suite compatible.
- [x] H2 Reject invalid input before starting the server. Keep input text, questions and external IDs out of reports.
- [x] H3 Compare decision agreement and probability changes against a BF16 reference. Test with the two Clef 2 quants.
- [x] H4 Verify the sample in the Batch Decisions parser, document the workflow and run the checks.

- H1–H2. All four existing reports stayed compatible. Tests rejected malformed records, duplicate fields, nonstandard JSON numbers and changed inputs. A simulated 10,000-row comparison produced a reusable report. Row 10,001 stopped the run before server startup.
- H3. On the same M5 Max, Clef 2 BF16, Q4 and Q8 matched all 12 labels in joint mode. No answer crossed 50% between rounds. Compared with BF16, Q4 had mean and maximum absolute probability changes of 0.00120 and 0.00473. Q8 had 0.00099 and 0.00542. These examples check the workflow only.
- H4. The Mac batch parser read all 12 rows, with six positive and six negative labels. All 14 evaluation tests and seven Python SDK tests passed.

## Server compiler reuse across worktrees

- Use the physical llama.cpp root as the default ccache base during compilation. Keep any explicit CCACHE_BASEDIR. CMake still configures and builds the target and validates the resulting server.
- Two clean directories with the same pin, nine patches and ccache 4.14.4 took 58.51 s cold and 18.35 s on reuse. The second build had 163 direct hits in 180 cacheable calls. The earlier base path with different capitalization gave zero hits.
- A temporary error in server-decision.h failed the warm build. Restoring the header passed the build and server checks. An explicitly empty CCACHE_BASEDIR stayed empty.

## Verdict roadmap

- [x] Check the shipped features against the release, model catalog and app controls.
- [x] Separate remaining Mac checks from proposed model work and define how to verify each result.
- [x] Link the roadmap from the README and check the Markdown links and sections.

## PR 80 · Decider recovery

- [x] F1. Check completed Metal work before readiness and before returning scores.
- [x] F2. Reserve exit 75 for a confirmed startup Metal memory error. Use 76 for other compute failures.
- [x] F3. Limit rapid compute restarts even when the health check briefly succeeds.
- [x] F4. Drain pending requests and reject late single and batch submissions.
- [x] F5. Preserve configuration edits during loading and conditional saves.
- [x] F6. Scope saved memory limits to the configured model path.
- [x] F7. Check the patch series, queue shutdown, failure handling and the packaged app.
- [x] F8. Document Flash memory tiers, recovery, reset and verification.

At the original head, an injected Metal error returned a score and three late tasks remained queued.
The updated build returned HTTP 500 without scores and left no queued tasks. All six injected scenarios passed,
including warmup, startup without warmup, serving and reload after sleep. The production binary excludes the injector.
The Flash and Clef 2 checks, 322 Swift tests, lint, SDK and edge tests, and debug signature verification passed.
The Flash check used the 16 GiB settings on a 128 GiB Mac. Physical 16 GiB validation remains separate.

## Clef 2 IQ1_M preview

- [x] Calibrate the routed experts and use the original BF16 export for quantization.
- [x] Check tensor types, artifact integrity and text decisions against BF16.
- [x] Verify the public model and checksum without changing the Q4 download.
- [x] Document the tested command and separate the 16 GB target from verified hardware.
- [x] Check the shared GPU exit codes, config writes, model-specific limits and restart guard.

On an M5 Max with 128 GB, IQ1_M and BF16 matched all 32 labels at a 0.5 threshold.
The largest probability change was 0.254. Peak server RSS was 10.11 GiB for IQ1_M with one 2,048-token slot.
A separate run with 32 varied inputs of 1,726 to 2,041 tokens peaked at 11.82 GiB.
These measurements do not establish compatibility with 16 GB Macs.
