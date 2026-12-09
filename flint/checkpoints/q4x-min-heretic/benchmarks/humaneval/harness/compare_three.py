"""Join the existing three HumanEval score files without running inference or generated code."""
import argparse
import hashlib
import json
from pathlib import Path

from flint_humaneval import DATASET_SHA256, load_tasks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", required=True, type=Path)
    parser.add_argument("--baseline", required=True, type=Path)
    parser.add_argument("--full", required=True, type=Path)
    parser.add_argument("--half", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    items = load_tasks(args.data)
    expected = [item["task_id"] for item in items]
    arms = {}
    sources = {}
    for name in ("baseline", "full", "half"):
        payload = getattr(args, name).read_bytes()
        score = json.loads(payload)
        if (score["dataset_sha256"], score["cap"], score["reasoning_effort"], score["temperature"]) != (
                DATASET_SHA256, 8192, "high", 0.0):
            raise ValueError(f"Incompatible generation settings for {name}")
        if [outcome["task_id"] for outcome in score["outcomes"]] != expected:
            raise ValueError(f"Incompatible task coverage or order for {name}")
        arms[name] = score["outcomes"]
        sources[name] = {"model": score["model"], "score_sha256": hashlib.sha256(payload).hexdigest(),
                         "clean_passed": score["clean_passed"], "strict_passed": score["strict_passed"]}
    if len({entry["model"] for entry in sources.values()}) != 3:
        raise ValueError("Three distinct model IDs are required")
    tasks = []
    for i, item in enumerate(items):
        record = {"task_id": item["task_id"], "entry_point": item["entry_point"]}
        for name, outcomes in arms.items():
            row = outcomes[i]
            record[name] = {k: row[k] for k in ("clean", "strict", "finish_reason", "completion_tokens")}
        tasks.append(record)
    result = {"dataset_sha256": DATASET_SHA256, "sources": sources, "tasks": tasks}
    args.out.write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    main()
