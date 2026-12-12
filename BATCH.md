# Batch decisions

Use **Decide** to ask the same questions about many texts. Compare a second model on the same records.

Try the [ten sample reviews](Scripts/product_reviews.jsonl) with the default product defect question. Each language has one positive and one negative example.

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

## Check local model files

Use Python 3.10+ and [build Verdict’s server](REFERENCE.md#build-from-source) first. Run these commands from the repository root with both models on disk. The script starts one temporary local server per run. It leaves your Verdict settings alone.

```sh
flash="$HOME/models/gguf/pplx-decider-flash-v1.3-GGUF"
clef="$HOME/models/gguf/clef-2-GGUF"
python3 -I -B Scripts/evaluate_model.py \
  --model "$flash/pplx-decider-flash-v1.3-Q8_0.gguf" \
  --projector "$flash/mmproj-pplx-decider-flash-v1.3-BF16.gguf" \
  --mode separate --output build/flash.json
python3 -I -B Scripts/evaluate_model.py \
  --model "$clef/clef-2-Q4_K_M.gguf" \
  --projector "$clef/mmproj-clef-2-BF16.gguf" \
  --mode joint --baseline build/flash.json --output build/clef.json
```

Choose a new output filename each time. Use `joint` for Clef 2. For Flash, choose `separate` or `isolated`. Flash always handles images in `separate` mode.

The script sends the ten reviews, two JSON invoices and two image questions. It runs one warm-up round and three measured rounds. Each report includes SHA-256 hashes for the model, projector, server and test cases.

- **Accuracy** uses the median probability for each of 16 answers. A score of 50% or more means yes.
- **Brier score** averages the squared difference between each median probability and its label. Lower is better.
- **Unstable answers** crossed 50% between measured rounds. A comparison also lists changes from the baseline, including improvements and regressions.
- **Time and memory** show median request time and peak server resident memory. Resident memory alone cannot tell you how much unified memory a model needs.

Use these cases to check that a model works. Before choosing a new model, compare it with its original weights and test it on separate examples from your workload.

### Compare on your own examples

Use examples you kept separate when choosing the question and threshold. Try [12 return requests](Scripts/return_requests.jsonl) first. In **Decide**, choose **Single** and **Boolean**, then enter “Is the customer asking to start a return now?”

To compare Clef 2 Q4 with its [BF16 export](REFERENCE.md#build-from-source), run both on the same Mac. The first command needs the full BF16 file and enough memory to load it. You can also use a smaller model as your baseline.

```sh
clef="$HOME/models/gguf/clef-2-GGUF"
question="Is the customer asking to start a return now?"
python3 -I -B Scripts/evaluate_model.py \
  --dataset Scripts/return_requests.jsonl --question "$question" \
  --model build/llama.cpp/clef-2-BF16.gguf \
  --projector "$clef/mmproj-clef-2-BF16.gguf" \
  --mode joint --output build/returns-bf16.json
python3 -I -B Scripts/evaluate_model.py \
  --dataset Scripts/return_requests.jsonl --question "$question" \
  --model "$clef/clef-2-Q4_K_M.gguf" \
  --projector "$clef/mmproj-clef-2-BF16.gguf" \
  --mode joint --baseline build/returns-bf16.json --output build/returns-q4.json
```

Use both options together. They replace the built-in cases. Supply up to 10,000 UTF-8 JSONL records in 16 MiB. Each needs nonempty `text` and a boolean `label` (`true` or `false`). The script stops on the first invalid record.

Keep the same question, texts, labels and row order for both runs. Reports use row numbers and omit text, questions and input IDs. Keep the reports private.

**Agreement** counts the fraction of matching yes or no answers. **Mean and maximum absolute changes** measure how far the median probabilities moved. Check accuracy separately. Both models can agree on a wrong answer.
