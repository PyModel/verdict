# Batch decisions

Use **Decide** to ask the same questions about many texts. Compare a second model on the same records.

## Run a batch

1. Start a model. In **Decide**, set your questions or use the default product defect question.
2. Open **Decision Tools → Batch Decisions…** and choose an **Input** file.
3. Select **Run Batch…** and choose a new JSONL filename. Use **Show in Finder** to locate the results.

Each record supplies `text`. Verdict ignores the editor text, images and extra columns. The optional `label` is your expected answer to the **first question**. Verdict sends only the text and questions to the local server.

Use UTF-8 CSV with a header.

```csv
text,label
"The lid leaks, even when closed.",true
Delivery was fast.,false
```

Or save one JSON object per line in a `.jsonl` file.

```jsonl
{"text":"The lid leaks, even when closed.","label":true}
{"text":"Delivery was fast.","label":false}
```

Use up to 10,000 records and 16 MiB per file. CSV supports 128 columns, quoted newlines and doubled quotes. Invalid CSV quoting stops the import. A malformed JSON line, a missing text or a CSV row with the wrong width produces a row error.

## Pause and resume

**Pause** keeps the saved rows. Choose **Resume…** to continue into a new file. After reopening Verdict, select the original input and choose the previous output under **Resume from**.

Keep the same input bytes, question order, model file and runtime settings. Verdict checks the model path and file metadata. It skips completed rows, including errors, and ignores a final unfinished line. Run a new batch after correcting input errors.

Results start with a JSON header containing the model name, row count and fingerprints. Each following line holds a one-based row number and either all answers or an error. Verdict saves each result before requesting the next. Service interruptions stop the run. Limit each result to 64 KiB and the output file to 64 MiB.

Keep results private. They include model and answer names, probabilities and available token counts. They omit source text, expected labels and credentials. Use only trusted result files. Fingerprints check compatibility and do not authenticate files.

## Read the scores

- **Yes or no** uses `true` at 50% or more and `false` below 50%.
- **Choice** uses the selected option. **Score** uses the most probable level. Supply the exact option key or title. Numeric keys start at zero.
- **Accuracy** counts correct answers among successful rows with a recognized label. Blank and unknown labels are excluded.
- **ECE** measures how closely confidence matches accuracy. Verdict averages the absolute gaps across ten equal confidence ranges, weighted by row count. Lower is better.

To compare models, finish the first run. Switch models and open **Batch Decisions…** again. Choose the same input and questions. Select the completed results under **Compare with** and run the second batch.

Changed answers count successful pairs. Paired scores use only recognized labels where both models answered. A regression changes a correct answer to a wrong one. An improvement does the reverse.
