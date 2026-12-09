# Flint throughput and vision comparison on M4 Pro

These measurements compare the original Q4X-min with the full-strength edit. Both ran in isolated processes using the installed Flint 0.2.0 engine and Metal libraries on one M4 Pro with 48 GB unified memory. The server used the official RadixArk DFlash2 drafter, a 35G cap and the stored, original weight formats.

| Run order | Original code | Full edit code | Change | Original prose | Full edit prose | Change |
|---|---:|---:|---:|---:|---:|---:|
| Original then full edit | 141.71 | 117.32 | -17.21% | 67.67 | 77.84 | +15.02% |
| Full edit then original | 145.39 | 141.35 | -2.77% | 91.59 | 89.02 | -2.81% |
| Both orders pooled | 144.79 | 130.20 | -10.08% | 84.45 | 86.47 | +2.39% |

Each cell is a median decode rate in tokens/s. Each arm and order included five fixed prompts per workload, one greedy decode of 1,024 tokens per prompt, and zero cached input tokens. Across orders the same five prompts were repeated. All four arms began on AC at nominal thermal state. Counter deltas recorded exactly one completion per measured request. The ranges and thermal transitions in the raw files matter when interpreting one-host comparisons.

| Workload, pooled | Original draft acceptance | Full edit draft acceptance | Original tokens per cycle | Full edit tokens per cycle |
|---|---:|---:|---:|
| Code | 46.86% | 50.56% | 4.050 | 3.993 |
| Prose | 25.92% | 31.95% | 2.553 | 2.175 |

## Context and vision

Both checkpoints returned the expected marker as the entire answer to a 121,077-token cold request. The original and full edit respectively took 202.25 and 196.95 s to the first token, with prefill rates of 598.66 and 614.77 tokens/s. Flint's sampled Metal allocation peaked at 23.42 and 23.70 GiB during these requests.

Both models transcribed the two lines of text and returned 294 for 42 × 7. Both identified the red circle, blue square and green triangle. The original gave upper left, upper right and lower center. The full-strength edit gave left, right and bottom center, omitting the vertical positions of the circle and square.

[Methods and reproduction](README.md) · [Machine-readable summary](results/summary.json) · [Primary original](results/baseline.jsonl) · [Primary full edit](results/candidate.jsonl) · [Reverse full edit](results/candidate-repeat.jsonl) · [Reverse original](results/baseline-repeat.jsonl)
