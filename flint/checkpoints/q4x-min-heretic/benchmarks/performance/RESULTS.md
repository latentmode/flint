# Flint Q4X-min at 0.5 edit strength on M4 Pro

The original and edited checkpoints ran one at a time on an M4 Pro Mac with 48 GB unified memory, using the installed Flint 0.2.0 engine, the same official RadixArk DFlash2 drafter, and a 35G memory cap. The measurements below compare the original Q4X-min with the 0.5 checkpoint.

| Short speed comparison | Original code | 0.5 code | Change | Original prose | 0.5 prose | Change |
|---|---:|---:|---:|---:|---:|---:|
| Control then 0.5 | 145.39 | 146.58 | +0.82% | 91.59 | 85.55 | -6.60% |
| 0.5 then control | 135.97 | 126.95 | -6.63% | 88.21 | 83.21 | -5.67% |
| Both bracketed comparisons pooled | 143.26 | 136.90 | -4.44% | 91.06 | 85.43 | -6.18% |
| Both earlier control loads vs the same 0.5 runs | 144.79 | 136.90 | -5.45% | 84.45 | 85.43 | +1.16% |

Each cell reports median decode tokens/s. The primary control was the original checkpoint's fresh load immediately before the first 0.5 load and another fresh load immediately after the final 0.5 load. The first row compares five observations per workload. The second row uses five more. The pooled row combines the ten observations per workload for each checkpoint. The final row shows the effect of substituting both earlier original-checkpoint loads for the primary controls. Each model and load received the same five fixed input variants per workload and returned 1,024 output tokens per request.

| Pooled primary workload | Original acceptance | 0.5 acceptance | Original tokens per speculative cycle | 0.5 tokens per speculative cycle |
|---|---:|---:|---:|---:|
| Code | 46.98% | 49.78% | 4.061 | 4.304 |
| Prose | 26.26% | 27.24% | 2.535 | 2.419 |

The raw request counters show one completion for every measured request, and all measured inputs were cold. Four power and thermal receipts give the actual machine conditions. Different output tokens and thermal changes can affect speculative decode speed.

| Primary arm, in execution order | Power | Starting thermal state | Ending thermal state |
|---|---|---|---|
| Original before | AC Power | nominal | fair |
| 0.5 first | AC Power | nominal | fair |
| 0.5 repeat | AC Power | nominal | fair |
| Original after | AC Power | nominal | fair |

## Context, memory and vision

The original's archived full measurement and the new 0.5 run both returned the exact marker for a 121,077-token cold input. Time to first token was 202.25 s for the original and 190.93 s for 0.5. Prefill was 598.66 and 634.16 tokens/s. Sampled Metal allocation peaks for those requests were 23.42 and 23.70 GiB.

Both models transcribed the two text lines and returned 294 for 42 × 7. Both recognized the red circle, blue square and green triangle. The original located them upper left, upper right and lower center. The 0.5 model gave left, right and bottom center, omitting the vertical position of the first two shapes.

[Methods and reproduction](README.md) · [Summary](results/summary.json) · [Earlier control receipts](results/baseline-provenance.json) · [Original before](results/baseline-repeat.jsonl) · [0.5 first](results/candidate.jsonl) · [0.5 repeat](results/candidate-repeat.jsonl) · [Original after](results/baseline-post.jsonl)
