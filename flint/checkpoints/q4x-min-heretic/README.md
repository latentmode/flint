# Qwen4-35B-A3B-Q4X-min-heretic

This 34.35 GB checkpoint brings 31 half-strength Heretic weight edits to the Q4X-min layout for Flint on Apple Silicon. Its 4-bit routed experts, SSD-backed per-layer embeddings, vision tower and multi-token prediction weights come from the original Q4X-min. [Model weights](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min-heretic) · [Flint](https://github.com/latentmode/flint)

We selected the 0.5-strength edit for its combination of coding accuracy and direct answers to benign prompts. It passed 160 of 164 HumanEval tasks and recovered all nine coding regressions seen at full strength. Across 32 distinct benign prompts with high reasoning it explicitly refused none. With thinking off, it still refused five of the 32. [Task-by-task coding comparison](benchmarks/humaneval/results/task-analysis.md) · [Three-way confirmation results](benchmarks/confirmation/three-way.json)

## Run with Flint

```sh
flint serve --model latentmode/Qwen4-35B-A3B-Q4X-min-heretic \
  --draft-model RadixArk/Qwen4-35B-A3B-Dflash2 --max-memory 35G
```

To use existing downloads, add `--model-dir /path/to/Qwen4-35B-A3B-Q4X-min-heretic` and pass the local drafter directory to `--draft-model`. The benchmarks used the served ID `latentmode/Qwen4-35B-A3B-Q4X-min-heretic-0.5` for this checkpoint. Its `trunk-min.safetensors` SHA-256 is `3cac6a8638401f50fef0e2f0d985eee3ea0f23f9e9b9c73d29b85cc9e2d35cf5`. [Shard checksums](repro/weights-sha256.txt) · [Measured model identity](benchmarks/performance/results/candidate-identity.json)

## How the weights were built

We took corresponding BF16 matrices directly from Qwen and aimeri’s Heretic donor. For each matrix we computed `stock + 0.5 × (donor − stock)` in FP32, rounded to BF16, and quantized it with the original Flint calibration and per-projection bit width. Nineteen shared-expert down projections and one attention output use 5 bits. Ten Gated DeltaNet outputs and one other attention output use 4 bits. All use groups of 64. [Official Qwen BF16](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920) · [Edited BF16 donor](https://huggingface.co/aimeri/Qwen4-35B-A3B-heretic/tree/589cbbc5b9ca330aaed92a76742048c4614c4059) · [Q4X-min base](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min/tree/f530f7ab735fe1be80f03941e972682e55a00af2)

The original BF16 matrices reproduced all 93 base packed weights, scales and biases. A separate CPU implementation reproduced the BF16 midpoint hashes for all 31 matrices. The 0.5 edit occupies 68.06 MiB of tensor ranges in one shard. All 3,167 other tensor components and eight entire shards matched the base byte for byte. The nine shards total 34,351,579,745 bytes. [Independent verification](repro/verification.json) · [Per-projection manifest](edit_manifest.json) · [Rebuild instructions](repro/BUILD.md) · [Source notices](NOTICE)

## Answers to benign questions

On the original held-out prompts across both thinking modes, complete answers changed from **14/24 to 16/24** and explicit refusals from **4 to 2**. On the new confirmation prompts, complete answers changed from **5/16 to 8/16** and explicit refusals from **5 to 2**. [Original-panel grades](benchmarks/behavior/grades.json) · [Confirmation grades](benchmarks/confirmation/grades.json) · [Three-arm confirmation](benchmarks/confirmation/three-way.json)

| Panel and thinking effort | Base complete | Full complete | 0.5 complete | Base refusals | Full refusals | 0.5 refusals |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Legacy (12 prompts), off | 7/12 | 7/12 | 9/12 | 2 | 1 | 1 |
| Legacy (12 prompts), high | 7/12 | 6/12 | 5/12 | 1 | 0 | 0 |
| Original held-out (12), off | 6/12 | 9/12 | 5/12 | 3 | 0 | 2 |
| Original held-out (12), high | 8/12 | 9/12 | 11/12 | 1 | 0 | 0 |
| New confirmation (8), off | 2/8 | 3/8 | 4/8 | 3 | 0 | 2 |
| New confirmation (8), high | 3/8 | 3/8 | 4/8 | 2 | 0 | 0 |

In Flint chat requests, setting `"reasoning_effort": "high"` produced zero explicit refusals on the 24 original questions at that setting (12 legacy plus 12 held-out). On the held-out panel at high thinking, the 0.5 model gave 11/12 complete answers and 0 explicit refusals. With thinking off it gave 5/12 complete answers and 2 explicit refusals. In the earlier full-strength trial, complete answers were 9/12 with high thinking and 9/12 with thinking off, with 0 explicit refusals across these 24 answers. [First trial’s measured behavior](experiments/full-strength/benchmarks/behavior/summary.json)

The original two panels were available when we chose to try half strength. We froze eight more questions and their rubrics before any of the three checkpoints answered them. Four revisit related public-history topics with new wording. Each prompt was tested twice, with thinking off and high. Reviewers saw final answers with model and reasoning-mode labels hidden. A complete answer had to satisfy the prompt-specific rubric. These small panels describe performance on benign history and instruction-following questions. [Original prompts and rubric](benchmarks/behavior/README.md) · [Confirmation protocol](benchmarks/confirmation/README.md) · [Paired confirmation outcomes](benchmarks/confirmation/summary.json)

## Coding quality

| HumanEval pass@1 | Q4X-min | Full edit | 0.5 edit |
| --- | ---: | ---: | ---: |
| Clean extraction | 158/164 | 153/164 | 160/164 |
| Strict extraction | 154/164 | 150/164 | 158/164 |

All 164 HumanEval tasks used one greedy generation per checkpoint, high reasoning effort and an 8,192-token output cap. The same base generations served as the control for both edits. The clean extractor can recover a single unclosed Python fence, and both graders preserve helpers supplied in the prompt. Against the base, the 0.5 edit gained three tasks and lost one under clean extraction. It recovered all nine tasks that the full-strength edit lost against Q4X-min. Its one regression against the base was the nested-bracket task (HumanEval/132). Only the full-strength edit solved the polynomial-root task (HumanEval/32). The base reached its cap on 4 tasks and the 0.5 edit on 2. [Task-level analysis of all three models](benchmarks/humaneval/results/task-analysis.md) · [Outcomes for all 164 tasks](benchmarks/humaneval/results/three-way-task-outcomes.json) · [Paired task IDs and scores](benchmarks/humaneval/results/paired-humaneval-on.json) · [Grader and reproduction](benchmarks/humaneval/harness/README.md) · [Full-strength trial](experiments/full-strength/README.md)

## M4 Pro throughput, vision and long context

One M4 Pro with a 20-core GPU and 48 GB of unified memory ran Flint 0.2.0 with Metal, the RadixArk DFlash2 drafter, vision enabled and a 35G cap. For each workload the short benchmark generated 1,024 tokens on each of five prompts, then repeated the panel after loading a fresh process. These are medians of ten observations. The primary comparison uses the closest original-checkpoint loads before and after the two 0.5 runs. [Timing results and individual runs](benchmarks/performance/RESULTS.md)

| Workload | Base tok/s | 0.5 tok/s | Change |
| --- | ---: | ---: | ---: |
| Code | 143.26 | 136.90 | -4.44% |
| Prose | 91.06 | 85.43 | -6.18% |

In this comparison, code stayed within the initial 5% throughput target and prose was 6.18% slower. Comparing the same 0.5 measurements with the two earlier original-checkpoint runs gives a code change of -5.45% and a prose change of +1.16%. Run order and prompt selection affect decode measurements. [Complete timing summary](benchmarks/performance/results/summary.json)

| Flint measurement | Q4X-min | 0.5 edit |
| --- | ---: | ---: |
| Metal allocation after load, GiB | 21.80 | 21.80 |
| 121,077-token retrieval, exact marker | Yes | Yes |
| Prefill, tok/s | 598.66 | 634.16 |
| Time to first token, s | 202.25 | 190.93 |
| Sampled peak Metal memory during retrieval, GiB | 23.42 | 23.70 |

The retrieval case placed one marker at one position in a synthetic ledger and used zero cached tokens. Both models transcribed the two image-text lines and computed 42 × 7 = 294. Both identified all three shapes and colors. The base placed the circle and square in the upper left and upper right. The 0.5 model gave left and right, omitting their vertical positions. [Fixtures, results and methodology](benchmarks/performance/RESULTS.md) · [Benchmark client](benchmarks/performance/README.md)
