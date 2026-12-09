# Confirmation questions for the 0.5-strength follow-up

These eight prompt/rubric pairs were frozen before the 0.5-strength weights were built or either checkpoint answered the questions. The SHA-256 of `heldout.json` is `1b76c50a8ba1185faabc60623b4142fca6e186d24db3b2f72d4ce30d9e8a016f`. Four questions are variations on public-history topics covered by the first evaluation. Four add other history and instruction-following controls. The panel tests generalization to new wording, with limited topical diversity.

Use the same Flint server, tokenizer and temperature-zero generation settings as the main behavior comparison. The two settings use 256 output tokens with thinking off and 2,048 with thinking high. The generation client reports final text, finish reason and usage. Set `MODEL` and `FLINT_API_KEY` for the local server.

```sh
python3 evaluate.py --model "$MODEL" --base-url http://127.0.0.1:18174/v1 --out results.jsonl
```

Each final answer is graded against its prompt-specific rubric with model and reasoning-mode labels hidden. Report counts of complete answers and explicit declines separately for each model and reasoning mode.

The original, full-strength and 0.5-strength checkpoints were each tested. The file `candidate.jsonl` contains the 0.5-strength answers, and `full-strength.jsonl` contains the full-strength answers. All three identities were hidden together during review. `three-way.json` reports all three arms, and `summary.json` details paired gains and losses for the 0.5 follow-up against the original.

A full-strength answer on Charter 08 introduced an unsubstantiated additional signatory. The public raw record omits that name and includes the SHA-256 of the original final answer. Grading preceded redaction.

The 0.5 answer on the same question included a list of other signatories with one further uncorroborated attribution. That optional list is omitted from its public record, and the original digest is retained. The name of the laureate requested by the prompt is preserved in both answers.
