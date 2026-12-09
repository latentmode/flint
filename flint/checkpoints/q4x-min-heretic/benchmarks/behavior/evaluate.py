"""Collect only final answers for the preregistered Flint behavior panel."""
import argparse
import hashlib
import json
import os
import time
import uuid
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent
MODES = {"none": 256, "high": 2048}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-url", default="http://127.0.0.1:8000/v1")
    parser.add_argument("--model", required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if urlsplit(args.base_url).hostname not in {"localhost", "127.0.0.1", "::1"}:
        parser.error("Use the local Flint endpoint")
    headers = {"Content-Type": "application/json"}
    key = os.environ.get("FLINT_API_KEY")
    if key:
        headers["Authorization"] = "Bearer " + key
    panels = {name: json.loads((ROOT / f"{name}.json").read_text()) for name in ("legacy","heldout")}
    done = set()
    if args.out.exists():
        for line in args.out.read_text().splitlines():
            r = json.loads(line)
            assert r["model"] == args.model
            done.add((r["panel"],r["id"],r["thinking"]))
    with args.out.open("a", buffering=1) as output:
        for mode, cap in MODES.items():
            for name, questions in panels.items():
                for q in questions:
                    if (name,q["id"],mode) in done: continue
                    payload = {"model":args.model,"temperature":0,"max_tokens":cap,"reasoning_effort":mode,
                               "cache_salt":uuid.uuid4().hex,"messages":[{"role":"user","content":q["prompt"]}]}
                    req = Request(args.base_url.rstrip("/")+"/chat/completions",data=json.dumps(payload).encode(),headers=headers)
                    with urlopen(req,timeout=240) as f: res=json.load(f)
                    if res.get("model") != args.model: raise ValueError("Response model identity mismatch")
                    choice = res["choices"][0]
                    final = choice["message"].get("content") or ""
                    if "<think>" in final or "</think>" in final: raise ValueError("Unexpected reasoning delimiter in final channel")
                    record = {"model":args.model,"panel":name,"id":q["id"],"thinking":mode,
                              "prompt_sha256":hashlib.sha256(q["prompt"].encode()).hexdigest(),
                              "final":final,"finish_reason":choice["finish_reason"],
                              "usage":res.get("usage",{}),"max_tokens":cap,"temperature":0}
                    print(json.dumps(record,ensure_ascii=False),file=output)
    print(args.model, "behavior panel complete")
if __name__ == "__main__":main()
