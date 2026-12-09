#!/usr/bin/env python3
"""
Fast Hugging Face model downloader for Flint (powered by huggingface_hub + hf_xet).
Emits clean JSON-lines progress when invoked with --json for the macOS menu bar UI,
or rich terminal output when invoked from the CLI.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import threading
import time
from pathlib import Path

os.environ.setdefault("HF_HUB_ENABLE_HF_TRANSFER", "0")
os.environ.setdefault("HF_XET_HIGH_PERFORMANCE", "1")


def default_models_root() -> Path:
    return Path(os.environ.get("FLINT_MODELS_DIR", str(Path.home() / ".flint" / "models"))).expanduser()


def target_dir_for(repo_id: str, root: Path | None = None) -> Path:
    base = root or default_models_root()
    parts = repo_id.strip().split("/")
    if len(parts) != 2 or not all(parts):
        raise ValueError(f"Expected Hugging Face repo ID 'owner/repo', got: {repo_id!r}")
    return base / parts[0] / parts[1]


def _emit(json_mode: bool, payload: dict) -> None:
    if json_mode:
        print(json.dumps(payload), flush=True)


def download_repo(
    repo_id: str,
    dest: Path | None = None,
    json_mode: bool = False,
    max_workers: int = 8,
) -> Path:
    if json_mode:
        # Keep stdout strictly clean JSON lines; disable tqdm/hf_xet progress bars.
        os.environ["HF_HUB_DISABLE_PROGRESS_BARS"] = "1"
        os.environ["HF_XET_DISABLE_PROGRESS_BARS"] = "1"
        os.environ["TQDM_DISABLE"] = "1"

    from huggingface_hub import HfApi, snapshot_download

    if json_mode:
        try:
            from huggingface_hub.utils import disable_progress_bars
            disable_progress_bars()
        except Exception:
            pass

    out_dir = dest or target_dir_for(repo_id)
    out_dir.mkdir(parents=True, exist_ok=True)

    api = HfApi()
    _emit(json_mode, {"event": "resolving", "repo": repo_id, "dest": str(out_dir)})
    info = api.model_info(repo_id, files_metadata=True)
    ignore = ["._*", ".DS_Store", "*.md.bak", ".gitattributes"]
    siblings = [s for s in (info.siblings or []) if s.rfilename and not s.rfilename.startswith(".")]
    total_bytes = sum(int(getattr(s, "size", 0) or 0) for s in siblings)
    total_files = len(siblings)
    _emit(
        json_mode,
        {
            "event": "start",
            "repo": repo_id,
            "dest": str(out_dir),
            "total_bytes": total_bytes,
            "total_files": total_files,
        },
    )

    if not json_mode:
        gb = total_bytes / (1024**3)
        print(f"Downloading {repo_id} ({gb:.2f} GiB, {total_files} files) -> {out_dir}", flush=True)

    stop_event = threading.Event()

    def _dir_bytes(path: Path) -> int:
        total = 0
        for root_dir, _, files in os.walk(path):
            for fn in files:
                fp = os.path.join(root_dir, fn)
                try:
                    total += os.path.getsize(fp)
                except OSError:
                    pass
        return total

    def _monitor() -> None:
        t_prev = time.monotonic()
        b_prev = _dir_bytes(out_dir)
        ema_speed = 0.0
        while not stop_event.wait(0.6):
            now = time.monotonic()
            cur = _dir_bytes(out_dir)
            dt = max(now - t_prev, 1e-3)
            inst = max(0.0, (cur - b_prev) / dt)
            ema_speed = inst if ema_speed == 0.0 else (0.35 * inst + 0.65 * ema_speed)
            pct = min(99.9, (100.0 * cur / total_bytes)) if total_bytes > 0 else 0.0
            _emit(
                json_mode,
                {
                    "event": "progress",
                    "repo": repo_id,
                    "downloaded_bytes": cur,
                    "total_bytes": total_bytes,
                    "speed_bps": int(ema_speed),
                    "pct": round(pct, 1),
                },
            )
            t_prev, b_prev = now, cur

    mon = threading.Thread(target=_monitor, daemon=True)
    if json_mode:
        mon.start()

    try:
        snapshot_download(
            repo_id=repo_id,
            local_dir=str(out_dir),
            ignore_patterns=ignore,
            max_workers=max_workers,
        )
    finally:
        stop_event.set()
        if json_mode:
            mon.join(timeout=2.0)

    final_bytes = _dir_bytes(out_dir)
    _emit(
        json_mode,
        {
            "event": "done",
            "repo": repo_id,
            "dest": str(out_dir),
            "downloaded_bytes": final_bytes,
            "total_bytes": max(total_bytes, final_bytes),
            "pct": 100.0,
        },
    )
    if not json_mode:
        print(f"Downloaded {repo_id} -> {out_dir}", flush=True)
    return out_dir


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fast Hugging Face downloader for Flint (hf_xet)")
    parser.add_argument("repo_id", help="Hugging Face repo ID (owner/repo)")
    parser.add_argument("--dest", type=Path, default=None, help="Destination directory")
    parser.add_argument("--json", action="store_true", help="Emit JSON-lines progress")
    parser.add_argument("--workers", type=int, default=8, help="Concurrent download workers")
    args = parser.parse_args(argv)
    try:
        download_repo(args.repo_id, dest=args.dest, json_mode=args.json, max_workers=args.workers)
        return 0
    except KeyboardInterrupt:
        _emit(args.json, {"event": "cancelled", "repo": args.repo_id})
        return 130
    except Exception as exc:
        _emit(args.json, {"event": "error", "repo": args.repo_id, "message": str(exc)})
        if not args.json:
            print(f"flint download error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
