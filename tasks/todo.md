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
