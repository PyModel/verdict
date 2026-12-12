# Verdict roadmap

Our next priorities are to verify Mac automation in the installed app and find out which models run well on Macs with less memory.

This plan starts from [Verdict 0.15.0](https://github.com/PyModel/verdict/releases/tag/v0.15.0). The priorities below are proposals.

## Available today

- Ask questions about text, PDFs and images locally with [Decider or Clef 2](REFERENCE.md#requirements).
- [Run a batch](BATCH.md) from CSV or JSONL, pause it, resume it and compare two models.
- Use [Mac shortcuts](REFERENCE.md#mac-shortcuts), the [Python and TypeScript clients](SDKs/README.md) or [Verdict MCP](https://github.com/PyModel/verdict-mcp).

## Now — verify Mac automation

Quick Decision, Services and Finder worked in a development build. Two checks remain on the installed release.

- [ ] **Share menu.** Enable the extension and share selected text through **Share → Verdict**. Confirm that **Open in Verdict** adds the text once to an editable draft and waits for the user to run it.
- [ ] **Shortcuts.** Save an **Ask Verdict** shortcut. Run it with two texts that give opposite answers. Check the probability in `answers.q1.noul` and the error shown when no model is ready.

## Next — test Macs with less memory

- [ ] **Check memory guidance.** Repeat the [same model tests](BATCH.md#check-local-model-files) on earlier Apple silicon Macs near the listed memory limits. Record the chip, memory, macOS version, model files and server build. Compare load failures, memory pressure and response times before changing the [requirements](REFERENCE.md#requirements).
- [ ] **Evaluate Flash Q6.** Compare `Q6_K` with the current `Q8_0` on [new labeled text](BATCH.md#compare-on-your-own-examples) in several languages. Include ambiguous requests. Run the built-in image tests separately. Report incorrect answers, changes in probability and memory use for each task.

**Why test Q6?** On one M5 Max with 128 GB of memory, Flash Q6 and Q8 both matched all 192 sentiment labels. Peak server memory fell from 5.99 to 4.89 GiB with Q6.

This measurement excludes some GPU memory. Keep Flash Q8 as the default until tests on other Macs and tasks show whether Q6 saves memory without losing accuracy.

## Later — consider more models

Audio decisions, custom models and an MLX runtime need compatible weights that can score Verdict questions. Before adding an option to the [model catalog](Sources/VerdictDomain/Models/ModelRelease.swift), compare its answers with a reference model, measure memory and speed, and test missing files and unsupported inputs.
