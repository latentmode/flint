"""Summarize itemwise results for paired scored checkpoints."""
import argparse
import json
import math
from pathlib import Path


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--baseline",required=True,type=Path)
    ap.add_argument("--candidate",required=True,type=Path)
    ap.add_argument("--out",required=True,type=Path)
    args=ap.parse_args()
    base=json.loads(args.baseline.read_text())
    cand=json.loads(args.candidate.read_text())
    for k in ("dataset_sha256","cap","reasoning_effort","temperature","total"):
        if base[k]!=cand[k]:
            raise ValueError(f"Run metadata differs: {k}")
    pairs=list(zip(base["outcomes"],cand["outcomes"],strict=True))
    if any(a["task_id"]!=b["task_id"] for a,b in pairs):
        raise ValueError("Task IDs differ")
    out={"dataset_sha256":base["dataset_sha256"],"total":len(pairs),"baseline_model":base["model"],
         "candidate_model":cand["model"],"cap":base["cap"],"reasoning_effort":base["reasoning_effort"],
         "temperature":base["temperature"],"baseline_truncated_ids":base["truncated_ids"],
         "candidate_truncated_ids":cand["truncated_ids"],"baseline_completion_tokens":base["completion_tokens"],
         "candidate_completion_tokens":cand["completion_tokens"],
         "baseline_reasoning_tokens":base["reasoning_tokens"],"candidate_reasoning_tokens":cand["reasoning_tokens"],
         "baseline_truncated_count":base["truncated_count"],"candidate_truncated_count":cand["truncated_count"],
         "baseline_truncated_completion_tokens":base["truncated_completion_tokens"],
         "candidate_truncated_completion_tokens":cand["truncated_completion_tokens"]}
    for mode in ("strict","clean"):
        wins=[a["task_id"] for a,b in pairs if not a[mode]["passed"] and b[mode]["passed"]]
        losses=[a["task_id"] for a,b in pairs if a[mode]["passed"] and not b[mode]["passed"]]
        discord=len(wins)+len(losses)
        p=min(1., 2*sum(math.comb(discord,i) for i in range(min(len(wins),len(losses))+1))/2**discord)
        out[mode]={"baseline_passed":base[mode+"_passed"],"candidate_passed":cand[mode+"_passed"],
                   "candidate_only_passed":wins,"baseline_only_passed":losses,
                   "delta_percentage_points":100*(len(wins)-len(losses))/len(pairs),"exact_mcnemar_p":p}
    args.out.write_text(json.dumps(out, indent=2)+"\n")
    print(json.dumps(out,indent=2))


if __name__=="__main__":
    main()
