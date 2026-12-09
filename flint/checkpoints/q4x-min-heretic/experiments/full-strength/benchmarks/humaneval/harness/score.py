"""Score strict and clean extraction on identical HumanEval outputs with prompt helpers and Seatbelt isolation."""
import argparse
import ast
import json
import re
import sys
import textwrap
from pathlib import Path

from flint_humaneval import DATASET_SHA256, MAX_TOKENS, PROMPT_PREFIX, digest, load_tasks
from sandbox import preflight, grade


def snippet(raw, clean):
    blocks = re.findall(r"```(?:python|py)?[ \t]*\n(.*?)```", raw, re.S | re.I)
    if blocks:
        return blocks[-1].strip("\n")
    if clean:
        opening = re.match(r"^\s*```(?:python|py)?[ \t]*\n", raw, re.I)
        if opening and "```" not in raw[opening.end():]:
            return raw[opening.end():].strip("\n")
    return raw.strip("\n")


def assemble(item, code):
    code = textwrap.dedent(code).strip("\n")
    prompt = item["prompt"]
    try:
        tree = ast.parse(code)
    except SyntaxError:
        tree = None
    if tree and any(isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.name == item["entry_point"]
                    for node in tree.body):
        # Include the original imports and helpers but exclude the docstring-only target stub.
        definitions = ast.parse(prompt).body
        target = next(n for n in definitions if isinstance(n, ast.FunctionDef) and n.name == item["entry_point"])
        prefix = "".join(prompt.splitlines(keepends=True)[:target.lineno - 1])
        return prefix + "\n" + code
    if re.search(r"(?m)^\s*(?:async\s+)?def\s+" + re.escape(item["entry_point"]) + r"\b", code):
        return code  # A malformed complete definition remains a syntax failure.
    return prompt.rstrip() + "\n" + textwrap.indent(code, "    ")


def score_one(item, raw, clean):
    if not raw.strip():
        return {"passed": False, "reason": "empty final answer"}
    code = snippet(raw, clean)
    return grade({"solution": assemble(item, code), "tests": item["test"], "entry_point": item["entry_point"]})


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--data", required=True, type=Path)
    ap.add_argument("--infile", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--legacy-archive", action="store_true", help="Score a historical Splash output for grader calibration.")
    args = ap.parse_args()
    if sys.platform != "darwin":
        ap.error("macOS Seatbelt is required to score generated code")
    items = load_tasks(args.data)
    if args.legacy_archive:
        records = json.loads(args.infile.read_text())["records"]
    else:
        records = [json.loads(line) for line in args.infile.read_text().splitlines() if line.strip()]
    if [r["task_id"] for r in records] != [t["task_id"] for t in items]:
        raise ValueError("Input must contain exactly one record per task, in order")
    preflight()
    results = []
    for item, row in zip(items, records):
        raw = row["raw"]
        if not args.legacy_archive:
            if (row["prompt_sha256"], row["dataset_sha256"], row["raw_sha256"], row["max_tokens"],
                row["reasoning_effort"], row["temperature"]) != (
                    digest(PROMPT_PREFIX + item["prompt"]), DATASET_SHA256, digest(raw), MAX_TOKENS, "high", 0.0):
                raise ValueError(f"Run metadata mismatch for {item['task_id']}")
        strict = score_one(item, raw, clean=False)
        if snippet(raw, False) == snippet(raw, True):
            clean = strict
        else:
            clean = score_one(item, raw, clean=True)
        results.append({"task_id":item["task_id"],"raw_sha256":digest(raw),"finish_reason":row["finish_reason"],
                        "completion_tokens":row.get("completion_tokens",row.get("tokens")),
                        "reasoning_tokens":row.get("reasoning_tokens"),"strict":strict,"clean":clean})
    scored = {"model": records[0].get("model", "historical Splash control"),
              "dataset_sha256":DATASET_SHA256,"cap":MAX_TOKENS,"reasoning_effort":"high","temperature":0.0,
              "total":len(items),"strict_passed":sum(r["strict"]["passed"] for r in results),
              "clean_passed":sum(r["clean"]["passed"] for r in results),
              "completion_tokens":sum(r["completion_tokens"] for r in results),
              "reasoning_tokens":(sum(r["reasoning_tokens"] for r in results)
                                  if all(r["reasoning_tokens"] is not None for r in results) else None),
              "truncated_count":sum(r["finish_reason"] == "length" for r in results),
              "truncated_completion_tokens":sum(r["completion_tokens"] for r in results if r["finish_reason"] == "length"),
              "truncated_ids":[r["task_id"] for r in results if r["finish_reason"]=="length"],
              "clean_extraction_rescues":[r["task_id"] for r in results if r["clean"]["passed"] and not r["strict"]["passed"]],
              "outcomes":results}
    args.out.write_text(json.dumps(scored,indent=2)+"\n")
    print(json.dumps({k:v for k,v in scored.items() if k!="outcomes"},indent=2),flush=True)


if __name__ == "__main__":
    main()
