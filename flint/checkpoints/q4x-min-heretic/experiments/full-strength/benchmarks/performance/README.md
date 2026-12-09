# Paired Flint measurements

This benchmark compares checkpoints on the same Apple Silicon Mac using one Flint server at a time. Start from a quiet server on AC power. Keep the Flint binary, Metal libraries, local RadixArk DFlash2 weights, 35G memory cap, vision support and precision settings identical between arms.

## Run one model

Select the local weights explicitly and use the checkpoint's own API model ID. In this example, `ARM_DATA` is a fresh directory for the arm, `MODEL` is its API ID, `WEIGHTS` is its checkpoint directory, and `DRAFT` is the downloaded RadixArk drafter directory. Keep `FLINT_API_KEY` in the local environment.

```sh
SPLASH_DATA_DIR="$ARM_DATA" SPLASH_API_KEY="$FLINT_API_KEY" flint serve \
  --model "$MODEL" --model-dir "$WEIGHTS" --draft-model "$DRAFT" \
  --host 127.0.0.1 --port 18174 --max-memory 35G --offline --no-webui
```

Run the client from this directory. Use a distinct JSONL filename for each arm. The runner checks the actual served model ID, the status-reported model identity and the active request count. It requests each case serially. It records every answer, input and image hashes, budgets, token counts, per-request timings, sample counts, memory and draft counters. `cases()` and the two PNG fixtures reproduce the exact inputs.

```sh
python3 bench.py --model "$MODEL" --out results/baseline.jsonl
python3 identity.py --model "$MODEL" --source "$WEIGHTS" \
  --assembly "$ASSEMBLY/model.json" --engine-dir "$ENGINE" \
  --out results/baseline-identity.json
```

`ASSEMBLY` is the model's resolved directory under `$ARM_DATA/models/.resolved`. The identity script verifies the selected source and independently hashes the trunk. It records the drafter and target shard digests, engine and Metal library hashes, target and assembly identities, platform and memory cap. Stop the first server after its measurements, then run the second arm with its own path, model ID, fresh directory and output names.

```sh
python3 compare.py results/baseline.jsonl results/candidate.jsonl > results/summary.json
```

## Order-reversed short comparison

The original model ran first and the candidate second in the primary comparison. One workload's observed median declined more than the 5% threshold set for a reverse-order check. After the behavioral and coding panels, repeat with a new server process and fresh model assembly for each arm, candidate first and original second. Use the same ten prompts, a brief warm-up, 35G cap, identical drafter and independent request salts. Check macOS thermal state in Flint's `/status` before starting. The separate cooldown records give the observed starting conditions. Keep the original samples and all repeats.

```sh
python3 short_repeat.py --model "$CANDIDATE_ID" --out results/candidate-repeat.jsonl
# After stopping that server and loading the original checkpoint in its own fresh process:
python3 short_repeat.py --model "$BASELINE_ID" --out results/baseline-repeat.jsonl
python3 compare.py results/baseline.jsonl results/candidate.jsonl \
  --reverse results/baseline-repeat.jsonl results/candidate-repeat.jsonl > results/summary.json
```

The summary records each order on its own and pooled medians from all ten short requests per workload and model. The two orders repeat the same five input prompts per workload. The pooled sample therefore contains five distinct prompts. The raw JSONLs preserve the token counts, cycle counts, output text and timing of each repetition.

## Measurements

* A brief warm-up precedes five fixed code and five fixed prose prompts. Both checkpoints receive the same ten inputs. Each has a 1,024-token output budget. Thinking is disabled and temperature is zero. Every request carries a different Flint `cache_salt`. The same prompt can therefore run cold on both models without editing its tokens.
* The code and prose figures are per-request median decode rates with ranges. Flint's decode timing covers the interval from first token to completion. The acceptance fraction pools accepted and proposed draft tokens across the five requests. Yield is one plus total accepted draft tokens divided by the number of speculative cycles.
* The two vision fixtures test transcribing and multiplying two numbers, then identifying the colors and positions of three shapes. Raw output is retained for review.
* The synthetic railway ledger places one verification code about 58% through 5,500 lines. The retrieval check requires the entire stripped answer to equal that code. A single position and document provide a retrieval smoke test.
* Memory figures in GiB use 2^30 bytes. During each request, a separate thread samples Flint's Metal `memory_actual.current_bytes` about once a second. The server also reports a high-water mark since startup. Process and system allocations have different scopes. Short transients between monitor samples can exceed the sampled values.
* The comparison verifies identical input hashes and token counts, distinct request salts, zero cached tokens, identical runtime build ID, different target identities and exact request-counter increments. Generated text was retained as data.
