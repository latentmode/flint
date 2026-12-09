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

## Chronology and reuse of the control

The original Q4X-min control was tested twice earlier on this Mac. The first load ran the full suite, and the second load ran a short repeat. Those control JSONLs and identity receipts are included byte-for-byte, with SHA-256 hashes in `results/baseline-provenance.json`. Both control processes were stopped before testing the 0.5 checkpoint. Both new 0.5 arms use the same Flint engine and Metal libraries, DFlash2 drafter, 35G setting, prompts and runner as the original controls. The chronology permits effects of run order or changing machine conditions.

The first 0.5 arm runs the full suite. The second starts a fresh server and assembly for the same 0.5 checkpoint, followed by an identical warm-up and ten short requests. Each short batch starts at nominal thermal state when available. The raw status and thermal receipts record actual conditions.

```sh
python3 short_repeat.py --model "$CANDIDATE_ID" --out results/candidate-repeat.jsonl
python3 compare.py results/baseline.jsonl results/candidate.jsonl \
  --repeat results/baseline-repeat.jsonl results/candidate-repeat.jsonl \
  --post-control results/baseline-post.jsonl > results/summary.json
```

The combined result includes ten observations per workload and model across two runs of five distinct prompts. The two earlier control series are retained as a sensitivity comparison. For the primary short speed result, a new baseline server follows the final candidate replicate, producing the chronological order immediate prior control, full 0.5 run, fresh 0.5 short replicate, fresh post-control. Timing uses the ten short requests from each arm. The two earlier baseline loads supply the separate sensitivity result under `combined`. The primary paired results and pooled medians are under `bracketed_short`.

## Measurements

* A brief warm-up precedes five fixed code and five fixed prose prompts. Both checkpoints receive the same ten inputs. Each has a 1,024-token output budget. Thinking is disabled and temperature is zero. Every request carries a different Flint `cache_salt`. The same prompt can therefore run cold on both models without editing its tokens.
* The code and prose figures are per-request median decode rates with ranges. Flint's decode timing covers the interval from first token to completion. The acceptance fraction pools accepted and proposed draft tokens across the five requests. Yield is one plus total accepted draft tokens divided by the number of speculative cycles.
* The two vision fixtures test transcribing and multiplying two numbers, then identifying the colors and positions of three shapes. Raw output is retained for review.
* The synthetic railway ledger places one verification code about 58% through 5,500 lines. The retrieval check requires the entire stripped answer to equal that code. A single position and document provide a retrieval smoke test.
* Memory figures in GiB use 2^30 bytes. During each request, a separate thread samples Flint's Metal `memory_actual.current_bytes` about once a second. The server also reports a high-water mark since startup. Process and system allocations have different scopes. Short transients between monitor samples can exceed the sampled values.
* The comparison verifies identical input hashes and token counts, distinct request salts, zero cached tokens, identical runtime build ID, different target identities and exact request-counter increments. Generated text was retained as data.
