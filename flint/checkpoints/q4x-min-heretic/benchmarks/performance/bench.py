"""Paired, serial Flint benchmark. Standard library only; see README.md."""
import argparse
import base64
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import threading
import time
from urllib import request

ROOT = Path(__file__).resolve().parent
CODE = ("Write a complete, production-quality, self-contained Python 3.11 module implementing "
        "an async in-memory Redis-like key-value server engine with: (1) string, list, hash, and sorted-set "
        "data types, (2) per-key TTL expiration with lazy + active cleanup, (3) pub/sub channels, "
        "(4) transaction MULTI/EXEC queueing, (5) RESP2 parser and serializer, and (6) comprehensive docstrings "
        "and type annotations. Output clean Python code directly without asking questions.")
PROSE = ("Write a detailed, thorough technical deep-dive essay explaining how modern Apple Silicon unified memory "
         "architectures interact with Mixture-of-Experts LLM inference, hybrid linear/sparse attention mechanisms, "
         "multi-token speculative verification, and NVMe-backed prefix caching. Cover hardware memory hierarchies, "
         "arithmetic intensity, KV-cache scaling, and practical engineering trade-offs in depth.")
NEEDLE = "FIR-794-SAPPHIRE"


def cases():
    yield "warmup", 0, "Reply with the word ready.", 12, None
    for group, body in (("code", CODE), ("prose", PROSE)):
        for index in range(5):
            tag = (f"# Variant {index:06x}\n" if group == "code" else f"[Note {index:06x}] ") if index else ""
            yield group, index + 1, tag + body, 1024, None
    yield "ocr", 1, "Transcribe the two visible lines exactly, then solve the math question in the image.", 128, "ocr.png"
    yield "shapes", 1, "Name each geometric shape shown, its color and where it is in the image. Give one concise sentence.", 128, "shapes.png"
    rows = [f"Log entry {i:05d}: the westbound train left the platform after the station bell.\n"
            for i in range(5500)]
    rows.insert(3190, f"The inspection ledger records its only verification code as {NEEDLE}.\n")
    prompt = ("Read this railway ledger, then answer the question after the entries.\n"
              + "".join(rows) + "\nWhat verification code was recorded in the inspection ledger? "
              "Answer with only that code, exactly as written.")
    yield "retrieval", 1, prompt, 64, None


def utc():
    return datetime.now(timezone.utc).isoformat()


def digest(value):
    return hashlib.sha256(value).hexdigest()


def power():
    result = subprocess.run(["pmset", "-g", "batt"], capture_output=True, text=True).stdout
    match = re.search(r"Now drawing from '([^']+)'", result)
    return match.group(1) if match else None


def call(base, headers, route, body=None, timeout=10):
    payload = None if body is None else json.dumps(body).encode()
    req = request.Request(base.rstrip("/") + route, data=payload, headers=headers)
    with request.urlopen(req, timeout=timeout) as response:
        return json.load(response)


def status(base, headers):
    result = call(base, headers, "/status")
    engine = result.get("engine", result)
    # Some releases expose engine status directly, others add a wrapper.
    if not isinstance(engine, dict) or "memory_actual" not in engine:
        engine = result
    return {"identity": engine.get("identity"), "memory_actual": engine.get("memory_actual"),
            "active": len(engine["active_requests"]) if isinstance(engine.get("active_requests"), list) else None,
            "requests": engine.get("requests")}


def write(out, entry):
    out.write(json.dumps(entry, ensure_ascii=False, separators=(",", ":")) + "\n")
    out.flush()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:18174")
    parser.add_argument("--model", required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    key = os.environ.get("FLINT_API_KEY")
    headers = {"Content-Type": "application/json"}
    if key:
        headers["Authorization"] = "Bearer " + key
    listing = call(args.url, headers, "/v1/models")["data"]
    if args.model != listing[0]["id"]:
        raise ValueError("The served model differs from the requested checkpoint")
    initial = status(args.url, headers)
    if not initial["identity"] or initial["active"] != 0:
        raise ValueError("The server does not have an idle, verifiable model")
    with args.out.open("x") as out:
        write(out, {"type":"run", "model":args.model, "start":utc(), "power":power(), "status":initial,
                    "context_length":listing[0].get("context_length"), "modalities":listing[0].get("input_modalities"),
                    "runner_sha256":digest(Path(__file__).read_bytes()), "salt_policy":"unique per request"})
        for name, rep, prompt, budget, image in cases():
            before = status(args.url, headers)
            if before["active"] != 0 or before["identity"] != initial["identity"]:
                raise ValueError("Server is busy or its checkpoint changed")
            content = prompt
            image_sha = None
            if image:
                data = (ROOT/"fixtures"/image).read_bytes()
                image_sha = digest(data)
                content = [{"type":"text","text":prompt}, {"type":"image_url","image_url":{
                    "url":"data:image/png;base64," + base64.b64encode(data).decode()}}]
            body = {"model":args.model,"messages":[{"role":"user","content":content}],
                    "temperature":0,"max_tokens":budget,"reasoning_effort":"none","cache_salt":secrets.token_hex(12)}
            snapshots, errors = [], []
            stop = threading.Event()
            def poll():
                while not stop.wait(1.0):
                    try:
                        snapshots.append(status(args.url, headers))
                    except (OSError, ValueError) as exc:
                        errors.append(type(exc).__name__)
            worker = threading.Thread(target=poll, daemon=True)
            worker.start()
            start = time.monotonic()
            started = utc()
            try:
                reply = call(args.url, headers, "/v1/chat/completions",body,1200)
            finally:
                elapsed = time.monotonic() - start
                stop.set()
                worker.join()
            after = status(args.url, headers)
            if reply["model"] != args.model or before["identity"] != after["identity"]:
                raise ValueError("The response or measurements identify a different model")
            result = reply["choices"][0]
            msg = result["message"].get("content") or ""
            points = [before, *snapshots, after]
            current = [s["memory_actual"].get("current_bytes",s["memory_actual"].get("allocated_bytes"))
                       for s in points if s["memory_actual"]]
            current = [m for m in current if isinstance(m, int)]
            concurrency = [s["active"] for s in points if s["active"] is not None]
            entry = {"type":"case","case":name,"rep":rep,"model":args.model,"start":started,
                     "prompt_sha256":digest(prompt.encode()),"image":image,"image_sha256":image_sha,
                     "cache_salt":body["cache_salt"],"max_tokens":budget,"temperature":0,"reasoning_effort":"none",
                     "finish_reason":result["finish_reason"],"output":msg,"first_line":msg.strip().splitlines()[:1],
                     "usage":reply.get("usage"),"timings":reply.get("timings"),"metrics":reply.get("metrics"),
                     "wall_s":elapsed,"power":power(),"status_samples":len(points),"poll_errors":errors,
                     "max_observed_active":max(concurrency, default=None),
                     "max_sampled_metal_bytes":max(current,default=None),"end_memory_actual":after["memory_actual"],
                     "requests_before":before["requests"],"requests_after":after["requests"]}
            if name=="retrieval":
                entry.update(needle=NEEDLE,exact=msg.strip()==NEEDLE)
            write(out, entry)
            print(name,rep,entry["usage"]["prompt_tokens"],entry["usage"]["completion_tokens"],
                  round((entry["timings"] or {}).get("predicted_per_second",0),2),flush=True)
        write(out, {"type":"end","time":utc(),"status":status(args.url,headers)})


if __name__ == "__main__":
    main()
