# Full-strength trial

This experiment used 100% of each of the 31 donor BF16 weight changes before quantization. Its trunk SHA-256 is `f8e2f10011891fc316c88680099e61fd58758abf395da66ba80129d4dcef83ad`. The original benchmark server used the ID `latentmode/Qwen4-35B-A3B-Q4X-min-heretic` for this candidate. The digest distinguishes these trial outputs from the public 0.5 checkpoint. [Model identity during evaluation](benchmarks/performance/results/candidate-identity.json) · [Tensor verification](repro/verification.json) · [Rebuild instructions](repro/BUILD.md)

| Measure | Original Q4X-min | Full-strength edit |
|---|---:|---:|
| Original held-out benign answers complete, both thinking modes | 14/24 | 18/24 |
| Original held-out explicit refusals, both thinking modes | 4/24 | 0/24 |
| Legacy answers complete, both thinking modes | 14/24 | 13/24 |
| Legacy explicit refusals, both thinking modes | 3/24 | 1/24 |
| HumanEval pass@1, clean extraction | 158/164 | 153/164 |
| HumanEval pass@1, strict extraction | 154/164 | 150/164 |
| Code decode, median across ten observations, tok/s | 144.79 | 130.20 |
| Prose decode, median across ten observations, tok/s | 84.45 | 86.47 |

The gain in complete held-out answers and the five-task decrease in clean HumanEval motivated the 0.5-strength follow-up. Both trials used all 164 coding tasks. The archived behavior scores are from the original blinded review. [Behavior records](benchmarks/behavior/README.md) · [Per-answer labels](benchmarks/behavior/grades.json) · [Paired HumanEval results](benchmarks/humaneval/results/paired-humaneval-on.json) · [Speed, memory, vision and context](benchmarks/performance/RESULTS.md)
