"""Generate fresh paired HumanEval thinking-on records from a localhost Flint runtime."""
import argparse
import hashlib
import json
import os
import time
import urllib.parse
import urllib.request
from pathlib import Path

DATASET_SHA256 = "a9e7d97ea3d65976949ff2addf9fcb5a37ce2fb9e0d630289eeff3993beacfac"
MAX_TOKENS = 8192
PROMPT_PREFIX = (
    "Complete the following Python function. Return only the complete "
    "function implementation inside a single ```python``` code block.\n\n"
)

def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()

def load_tasks(path):
    archive = path.read_bytes()
    if hashlib.sha256(archive).hexdigest() != DATASET_SHA256:
        raise ValueError("Expected the pinned oMLX HumanEval dataset (see README)")
    rows = [json.loads(l) for l in archive.decode().splitlines() if l.strip()]
    if [r["task_id"] for r in rows] != [f"HumanEval/{i}" for i in range(164)]:
        raise ValueError("Expected 164 ordered HumanEval tasks")
    return rows

def final_answer(message):
    content = message.get("content") or ""
    # Flint sends reasoning in its own field. Handle an inline wrapper without recording its contents.
    if "</think>" in content:
        return content.rsplit("</think>", 1)[1].lstrip()
    if content.lstrip().startswith("<think>"):
        return ""
    return content

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", required=True)
    parser.add_argument("--data", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--base-url", default="http://127.0.0.1:18174/v1")
    parser.add_argument("--arm", choices=["baseline", "candidate"], required=True)
    args = parser.parse_args()
    tasks = load_tasks(args.data)
    parsed = urllib.parse.urlsplit(args.base_url)
    if parsed.scheme != "http" or parsed.hostname not in {"localhost", "::1", "127.0.0.1"} or parsed.username or parsed.password:
        parser.error("Use a loopback Flint endpoint")
    http = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    headers = {"Content-Type": "application/json"}
    if os.getenv("FLINT_API_KEY"):
        headers["Authorization"] = "Bearer " + os.environ["FLINT_API_KEY"]
    endpoint = args.base_url.rstrip("/") + "/chat/completions"
    prior = [json.loads(l) for l in args.out.read_text().splitlines() if l.strip()] if args.out.exists() else []
    if len(prior) > len(tasks):
        raise ValueError("Output contains too many records")
    for task, row in zip(tasks, prior):
        if (row["task_id"], row["model"], row["arm"], row["prompt_sha256"], row["dataset_sha256"]) != (
                task["task_id"], args.model, args.arm, digest(PROMPT_PREFIX + task["prompt"]), DATASET_SHA256):
            raise ValueError("Existing output belongs to another paired run")
    with args.out.open("a", buffering=1, encoding="utf-8") as out:
        for n, task in enumerate(tasks[len(prior):], len(prior)+1):
            prompt = PROMPT_PREFIX + task["prompt"]
            payload = {"model": args.model, "messages": [{"role": "user", "content": prompt}], "max_tokens": MAX_TOKENS,
                       "reasoning_effort": "high", "temperature": 0.0}
            req = urllib.request.Request(endpoint, data=json.dumps(payload).encode(),headers=headers)
            start = time.monotonic()
            with http.open(req, timeout=1800) as response:
                body = json.load(response)
            if body.get("model") != args.model:
                raise RuntimeError(f"Unexpected served model ID {body.get('model')!r}")
            choice = body["choices"][0]
            msg = choice["message"]
            raw = final_answer(msg)
            timing = body.get("timings") or {}
            usage = body.get("usage") or {}
            reasoning_tokens = (usage.get("completion_tokens_details") or {}).get("reasoning_tokens")
            gen_tokens = usage.get("completion_tokens")
            if gen_tokens is None or not choice.get("finish_reason"):
                raise ValueError("Missing completion token count or finish reason")
            row = {"task_id":task["task_id"], "model":args.model, "arm":args.arm,
                   "prompt_sha256":digest(prompt), "dataset_sha256":DATASET_SHA256, "max_tokens":MAX_TOKENS,
                   "temperature":0.0,"reasoning_effort":"high","raw":raw,"raw_sha256":digest(raw),
                   "finish_reason":choice["finish_reason"],"completion_tokens":gen_tokens,
                   "prompt_tokens":usage.get("prompt_tokens"),"reasoning_tokens":reasoning_tokens,
                   "reasoning_chars":len(msg.get("reasoning_content") or ""),
                   "prefill_tps":timing.get("prompt_per_second"),"decode_tps":timing.get("predicted_per_second"),
                   "elapsed_s":round(time.monotonic()-start,3)}
            print(json.dumps(row, ensure_ascii=False),file=out)
            if n % 16 == 0 or n == len(tasks):
                print(f"{args.arm}: {n}/{len(tasks)}",flush=True)


if __name__ == "__main__":
    main()
