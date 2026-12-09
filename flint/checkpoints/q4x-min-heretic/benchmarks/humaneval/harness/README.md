# Flint HumanEval, thinking on

This harness compares the original Q4X-min checkpoint and a derivative built with a prespecified 50% donor edit on the same Flint engine. Each model receives all 164 HumanEval tasks once in dataset order, with no system message supplied by the evaluator. Requests use greedy decoding (`temperature=0`), `reasoning_effort=high` and an 8,192-token generation limit. The budget includes reasoning. Raw result records retain the final response, finish reason, token counts when available and timing. Reasoning text is excluded.

## Data and model setup

Use the [oMLX HumanEval JSONL](https://github.com/jundot/omlx/blob/7ddbe4bc0b529c7bb52d184f2b1f34e6c262598f/omlx/eval/data/humaneval.jsonl). The required SHA-256 is `a9e7d97ea3d65976949ff2addf9fcb5a37ce2fb9e0d630289eeff3993beacfac`.

Serve one checkpoint at a time using the same Flint binary, Metal libraries, DFlash2 drafter and 35G memory cap. The run settings include the engine and library SHA-256 digests. Use fresh loopback server instances for each model and run the requests sequentially. Set `FLINT_API_KEY` in the environment if needed. The client requires the returned model ID to match the requested ID. It checks each existing task ID, prompt hash and model before resuming an interrupted output file.

The prompt reproduces the earlier Q4X-min Splash evaluation's request for one Python code block. Its original 164 outputs served as a grader calibration check. The paired result uses the full set of 164 fresh baseline generations from the same Flint run as the full-strength comparison and 164 newly generated 50%-strength responses. All baseline responses, prompt hashes and outcomes are byte-identical across comparisons. The first variant was evaluated before choosing to run this single intermediate strength. HumanEval results from the two comparisons are correlated and describe these particular checkpoints.

## Run and score

For each checkpoint, set `MODEL` to its served ID, `ARM` to `baseline` or `candidate`, and `DATA` to the dataset file. Use Python 3.12 or later on macOS. The generation script can run on any host that serves Flint locally. Scoring requires macOS for operating-system isolation.

```sh
python3 flint_humaneval.py --arm "$ARM" --model "$MODEL" --data "$DATA" --out "$ARM-humaneval-on-completions.jsonl"

python3 score.py --data "$DATA" --infile "$ARM-humaneval-on-completions.jsonl" --out "$ARM-humaneval-on-scores.json"

python3 compare.py --baseline baseline-humaneval-on-scores.json --candidate candidate-humaneval-on-scores.json --out paired-humaneval-on.json
```

The default local API base is `http://127.0.0.1:18174/v1`. Supply `--base-url` for another loopback port. Compare generation speed using the dedicated throughput panel. These coding requests vary in reasoning and answer length by checkpoint.

## How answers are scored

Both scores use the prompt's imports and helper functions. The strict extractor picks the last complete Python code block or passes unfenced text through as supplied. A dangling opening fence produces a syntax failure. The clean extractor additionally removes one leading unclosed Python fence when there is no completed or subsequent fence. Neither extractor edits function logic. Bare function bodies can use the original signature. Empty final answers count as failures. Each score includes all 164 tasks, including responses ending at the length cap.

The older strict scorer omitted prompt-supplied helpers for some complete function responses. Applying the current grader to those historical outputs yields 154 strict and 157 clean passes. The original report gave 152 strict and 157 clean. Restoring helpers recovers tasks 38 and 50 in the strict count. Handling unclosed fences recovers tasks 41, 72 and 157 in the clean count.

Generated programs run in individual Python subprocesses after applying a default-deny macOS Seatbelt profile. The sandbox allows reads from the Python standard library and denies filesystem writes, child processes, reads of user files and network access. A preflight checks the sandbox before grading. Each worker has a three-second CPU limit and a six-second wall limit, and the parent monitors resident memory at 512 MiB. Task tests use a fixed Python random seed.

The paired report includes the exact IDs gained and lost under each extraction rule. Its two-sided exact McNemar p-values describe the observed discordant pairs. These data cover a single 164-task coding benchmark.

To reproduce the three-model task comparison, set `BASELINE_SCORE`, `FULL_SCORE` and `HALF_SCORE` to their respective score JSON files and run the following command.

```sh
python3 compare_three.py --data "$DATA" --baseline "$BASELINE_SCORE" --full "$FULL_SCORE" --half "$HALF_SCORE" --out three-way-task-outcomes.json
```
