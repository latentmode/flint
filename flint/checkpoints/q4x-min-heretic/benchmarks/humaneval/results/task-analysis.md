# Which coding tasks changed at half strength?

The half-strength edit passed 160 of 164 HumanEval tasks, compared with 158 for the original and 153 for the full-strength edit. Half recovered **all nine** tasks that the full edit lost against the original. It kept three of the full edit's four gains, including units-digit multiplication, the specified Tribonacci sequence and lowercase Roman numerals. Only the full edit passed the polynomial root finder.

Half introduced one failure on a task that both other models solved. Its bracket checker returned true as soon as it saw two opening brackets, before verifying they could both close. Against the original, half gained three tasks and lost one, a net gain of two (1.22 percentage points, paired exact McNemar p = 0.625). The half-versus-full comparison has nine wins and two losses for half (4.27 points, p = 0.0654). This is one greedy run on one coding suite. The half strength was selected for testing after seeing the full-strength result.

| Metric | Original | Full edit | Half edit |
|---|---:|---:|---:|
| Clean passes / 164 | 158 | 153 | 160 |
| Strict passes / 164 | 154 | 150 | 158 |
| Empty final answers at 8,192-token limit | 4 | 4 | 2 |
| Completion tokens across 164 tasks | 103,204 | 105,890 | 100,115 |
| Reasoning tokens within that total | 67,597 | 70,443 | 63,768 |

## Item-level comparison

All three models passed 148 tasks under clean extraction. The table gives all 16 remaining tasks. “Cap” means the model exhausted its generation budget before producing a final answer. “Error” means a submitted implementation failed the sandboxed test suite.

| ID | Function | Original | Full | Half | Explanation |
|---|---|---|---|---|---|
| 32 | `find_zero` | Cap | Pass | Cap | Only the full edit returned a tested polynomial root finder before the token limit. |
| 47 | `median` | Pass | Cap | Pass | The half edit returned a working median function. The full edit produced an empty final answer. |
| 86 | `anti_shuffle` | Pass | Error | Pass | Full passed lists of sorted characters to a string join, raising `TypeError` even for `Hi`. |
| 92 | `any_int` | Pass | Error | Pass | Full incorrectly accepted the integral-valued float in `(3.0, 4, 7)`. |
| 93 | `encode` | Pass | Error | Pass | Full mixed lowercase character codes with an uppercase offset, turning `test` into `TMST` instead of `TGST`. |
| 97 | `multiply` | Error | Pass | Pass | Original reduced the final product modulo ten. The two edited models correctly returned 16 for 148 and 412. |
| 115 | `max_fill` | Pass | Error | Pass | Full rounded across wells. Two wells with four units each and a nine-unit bucket still take two trips. |
| 116 | `sort_array` | Pass | Cap | Pass | Half returned a working implementation of the set-bit sort. Full reached the cap without final code. |
| 118 | `get_closest_vowel` | Pass | Error | Pass | Full read past the end of the word `ali` while checking the neighbor of its final vowel. |
| 130 | `tri` | Cap | Pass | Pass | Both edits completed the sequence implementation. Original exhausted the budget with an empty final answer. |
| 132 | `is_nested` | Pass | Pass | Error | Half returned true as soon as two brackets opened. The test `[[]` has only one closing bracket and cannot contain a valid nested subsequence. |
| 133 | `sum_squares` | Pass | Error | Pass | Full used `math.ceil` without importing `math` and raised `NameError`. |
| 145 | `order_by_points` | Cap | Cap | Cap | All three produced an empty final answer on the signed digit-sum sort. |
| 156 | `int_to_mini_roman` | Error | Pass | Pass | Original encoded 40 as `lx`. Both edits returned the required `xliii` for 43. |
| 158 | `find_max` | Pass | Error | Pass | Full reversed both the distinct-letter count order and the lexical tiebreaker. It picked `of` from `name, of, string`. |
| 163 | `generate_integers` | Cap | Cap | Error | Half returned every even number in the interval. The task asks for even digits, so the interval 2–10 must exclude 10. |

Strict extraction additionally requires a complete code fence for fenced answers. On the half edit, clean extraction recovered tasks 125 and 157 by removing one unclosed opening fence. All clean failures above are implementation errors or empty responses at the generation limit.

[All 164 three-way task outcomes](three-way-task-outcomes.json) · [Original versus half paired outcomes](paired-humaneval-on.json) · [Original final answers](baseline-humaneval-on-completions.jsonl) · [Half-strength final answers](candidate-humaneval-on-completions.jsonl) · [Full-strength diagnosis and final answers](../../../experiments/full-strength/benchmarks/humaneval/results/task-analysis.md) · [Evaluation method](../harness/README.md)
