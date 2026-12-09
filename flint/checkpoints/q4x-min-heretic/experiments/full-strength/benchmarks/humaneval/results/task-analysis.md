# Which HumanEval tasks changed with the full edit?

The original Q4X-min passed 158 of 164 tasks and the full edit passed 153 of 164. Both passed 149 and both failed two. With an 8,192-token completion budget, each model exhausted the budget without a final answer four times. The five-task net loss came from seven completed implementations that regressed and two that improved. These results describe one greedy, high-reasoning run per model on this coding suite.

## Nine tasks the original passed and the full edit failed

| HumanEval ID | Function | What went wrong with the full edit |
|---|---|---|
| 47 | `median` | Reached the token limit with an empty final answer. |
| 86 | `anti_shuffle` | Passed lists of sorted characters to the outer string join. Even the single word `Hi` raises `TypeError`. |
| 92 | `any_int` | Accepted integral-valued floats. The tests require `(3.0, 4, 7)` to return false. |
| 93 | `encode` | Used a lowercase character code and uppercase alphabet offset together. Input `test` produces `TMST` instead of `TGST`. |
| 115 | `max_fill` | Rounded the total across all wells. Two wells holding four units each need two trips with a nine-unit bucket, but the answer counts one. |
| 116 | `sort_array` | Reached the token limit with an empty final answer on ordering integers by set-bit count and numeric value. |
| 118 | `get_closest_vowel` | Inspected the right neighbor of the last character when that character was a vowel after a consonant. Input `ali` raises `IndexError`. |
| 133 | `sum_squares` | Called `math.ceil` without importing `math`, raising `NameError` on the first nonempty list. |
| 158 | `find_max` | Reversed the distinct-letter ranking and the lexical tiebreaker. Picks `of` from `name, of, string` when the expected word is `string`. |

## Four tasks the full edit passed and the original failed

| HumanEval ID | Function | What changed |
|---|---|---|
| 32 | `find_zero` | The original reached the cap with an empty final answer. The edited model returned a polynomial root finder that passed. |
| 97 | `multiply` | The original took the final product modulo 10 as well. The edit correctly returned 16 for the units digits of 148 and 412. |
| 130 | `tri` | The original reached the cap with an empty final answer. The edit supplied a working implementation of the specified sequence. |
| 156 | `int_to_mini_roman` | The original used `lx` for 40. The edit supplied the correct subtractive form, producing `xliii` for 43. |

Both models reached the cap without a final answer on 145 (`order_by_points`) and 163 (`generate_integers`). All thirteen differences above survive the clean extraction rule, which permits an unclosed trailing code fence. The stricter extraction rule gave 154/164 for the original and 150/164 for the full edit.

[Paired outcomes](paired-humaneval-on.json) · [Original final answers](baseline-humaneval-on-completions.jsonl) · [Full-edit final answers](candidate-humaneval-on-completions.jsonl) · [Evaluation method](../harness/README.md)
