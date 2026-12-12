<p align="center">
  <img src="assets/banner.svg" alt="Verdict" width="100%">
</p>

<p align="center">
  <a href="https://github.com/PyModel/verdict/actions/workflows/ci.yml"><img src="https://github.com/PyModel/verdict/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://verdict.pymodel.com/download"><img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fverdict.pymodel.com%2Fv1%2Fbadges%2Fdownloads.json" alt="Downloads"></a>
  <a href="https://hits.sh/github.com/PyModel/verdict/"><img src="https://hits.sh/github.com/PyModel/verdict.svg?label=visitors&color=555555" alt="Visitors"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+"></a>
  <a href="Package.swift"><img src="https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white" alt="Swift 6.2"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/Apple%20silicon-required-555555" alt="Apple silicon"></a>
  <a href="https://github.com/ggml-org/llama.cpp"><img src="https://img.shields.io/badge/runtime-llama.cpp-1f6feb" alt="llama.cpp"></a>
</p>

## What is Verdict?

Verdict answers questions about text, PDFs and images locally on your Mac.

- Give it a customer review and ask whether the product broke.
- Get a probability for each possible answer, such as low, medium or high severity.
- Use it from your app or coding agent without sending the review to a cloud model.

## How it works

| 01 | 02 | 03 | 04 | 05 |
|:---:|:---:|:---:|:---:|:---:|
| [![From request to answers](assets/guide/01.svg)](assets/guide/01.svg) | [![One review, two questions](assets/guide/02.svg)](assets/guide/02.svg) | [![Choose a model](assets/guide/03.svg)](assets/guide/03.svg) | [![Check both files](assets/guide/04.svg)](assets/guide/04.svg) | [![Send a request](assets/guide/05.svg)](assets/guide/05.svg) |

```mermaid
flowchart LR
    A[Client] --> B[Decisions API] --> C[Model] --> D[Answers]
```

| Stage | What it does | Input → Output |
| --- | --- | --- |
| Client | Pairs the review with your questions | Review → Request |
| Decisions API | Reads the request on your Mac | Request → Model input |
| Model | Scores the possible answers | Model input → Probabilities |
| Answers | Groups the results by question | Probabilities → JSON |

1. Put the review in `state` and name each check in `questions`.
2. Send both to `/v1/decisions`.
3. Read `defect` to see how likely a defect is. Compare the three scores in `severity`.

## Key features

- **Decide** · Ask yes or no questions, choose a label or rate a score. Save questions as templates.
- **Batch decisions** · [Run a CSV or JSONL file](BATCH.md), pause and resume, or compare two models.
- **Images** · Send up to 32 images in `images` if they fit in the model’s context.
- **Models** · Decider supports `separate` and `isolated`. Clef 2 scores questions together. Omit `mode` for Clef 2.
- **Agents** · Connect [Verdict MCP](https://github.com/PyModel/verdict-mcp) to check claims against evidence.

## Quickstart

### Requirements

Use an **Apple silicon Mac with macOS 14 or later**. Start with Decider Flash.
Allow 6 GB of disk space. We recommend 16 GB of memory. See [all model requirements](REFERENCE.md#requirements).

### Install

1. Download `Verdict-<version>.dmg` from the [latest release](https://github.com/PyModel/verdict/releases/latest). Check it against the `.sha256` file.
2. Open the disk image. Drag `Verdict.app` to `Applications` and open it.
3. In **Overview**, choose **Decider Flash**. If Verdict finds the files, select **Use Flash v1.3** or **Start Verdict**. Otherwise, select **Download and Start**.
4. Wait for **Ready** in the menu bar.

**Prefer [Clef 2 Q4](https://huggingface.co/py-model/clef-2-GGUF)?** Allow 34 GB of disk space and at least 36 GB of memory. We recommend 48 GB.
Choose **Clef 2 (Q4_K_M)**. If Verdict finds both files, select **Use Clef 2 Q4_K_M** or **Start Verdict**. Otherwise, select **Download and Start**.

If your build only supports local files, follow [manual setup](REFERENCE.md#download-clef-2-q4). If Clef 2 is missing from the list, [build from source](REFERENCE.md#build-from-source).

**Need a smaller Clef 2 model?** [Clef 2 IQ1_M](https://huggingface.co/py-model/clef-2-GGUF#small-model-preview) is an experimental 22.04 GB download for text and JSON.
Use the standalone server instructions in the model card. IQ1_M is unavailable in the app picker.
If the server stops, check the [GPU exit codes and recovery steps](REFERENCE.md#gpu-failure-recovery).
We tested it on a 128 GB Mac. We still recommend Decider Flash for 16 GB Macs until we verify IQ1_M on that hardware.

### Usage

Open **Decide**. Select **Load example**, then **Run Decision**. Try [files and Shortcuts](REFERENCE.md#use-the-mac-app) or the [Python and TypeScript clients](SDKs/README.md).

To call the API directly, run this in Terminal. Replace `8012` if the menu shows a different port.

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

Check the probability of each answer before you act. See [settings](REFERENCE.md#configuration) and [network access](REFERENCE.md#use-from-another-mac).

See the [roadmap](roadmap.md) for upcoming Mac and model tests.

## Repository structure

```text
Sources/    Mac app, model setup and server controls
Extensions/ macOS Share extension
SDKs/       Python and TypeScript clients
Tests/      Swift tests
Scripts/    Build, test and packaging tools
patches/    Changes to llama.cpp for the Decisions API
```

Verdict is an independent PyModel project. Perplexity AI and Cloudflare do not sponsor or endorse it.

## License

Verdict is released under the [MIT License](LICENSE). The bundled llama-server and its components keep their own
licenses, listed in [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES). The Decider model weights are licensed by Perplexity
AI under the Apache License 2.0 and the Clef 2 model weights by Cloudflare under the Apache License 2.0; neither is
part of this repository.

© 2026 PyModel LLC
