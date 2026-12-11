#!/usr/bin/env python3
"""
Fast, resilient Hugging Face model downloader for Flint.
Runs `huggingface_hub.snapshot_download` (powered by `hf_xet`) in a worker
subprocess, with:
  - Explicit `.flint-downloading.json` / `.flint-complete.json` state markers
    so interrupted downloads are never misclassified as installed models
  - Automatic retry with backoff on Wi-Fi switches / transient network drops
  - Clean SIGTERM pause that preserves partial files for instant resume
  - Post-download file verification before marking a model complete
  - Clean JSON-lines progress when invoked with --json for the macOS app.
    Progress counts bytes received from the network, as reported by hf_xet:
    xet holds data in memory until it can write each file in order, so the
    bytes on disk can sit near zero for minutes while a download is running.
"""
from __future__ import annotations

import argparse
from collections import deque
import fnmatch
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import threading
import time

os.environ.setdefault("HF_HUB_ENABLE_HF_TRANSFER", "0")
os.environ.setdefault("PYTHONDONTWRITEBYTECODE", "1")

DOWNLOADING_MARKER = ".flint-downloading.json"
COMPLETE_MARKER = ".flint-complete.json"
IGNORE_PATTERNS = ["._*", ".DS_Store", "*.md.bak", ".gitattributes", ".flint-*"]
WEIGHT_EXTENSIONS = (".safetensors", ".gguf", ".bin", ".npz", ".mlx")
RETRY_BACKOFF_SECONDS = [2, 3, 4, 5, 6, 8, 10, 10, 12, 15, 15, 15]
# Prefix of the worker's byte-count lines on stdout, read by the parent.
WORKER_PROGRESS_PREFIX = "@flint-progress "

_FATAL_ERROR_SUBSTRINGS = (
    "401 client error",
    "403 client error",
    "404 client error",
    "repository not found",
    "repositorynotfounderror",
    "gatedrepoerror",
    "gated repo",
    "cannot access gated repo",
    "entrynotfounderror",
    "invalid repo",
    "no space left on device",
    "enospc",
    "permissionerror",
    "permission denied",
    "unauthorized",
)


def split_repo_spec(spec: str) -> tuple[str, str | None]:
    """Split 'owner/repo' or 'owner/repo:file_or_pattern' into (repo_id, file_filter)."""
    raw = spec.strip()
    if ":" in raw:
        repo_part, file_part = raw.split(":", 1)
        repo_id = repo_part.strip()
        file_filter = file_part.strip() or None
        return repo_id, file_filter
    return raw, None


def default_models_root() -> Path:
    return Path(os.environ.get("FLINT_MODELS_DIR", str(Path.home() / ".flint" / "models"))).expanduser()


def target_dir_for(repo_spec: str, root: Path | None = None) -> Path:
    base = root or default_models_root()
    repo_id, _ = split_repo_spec(repo_spec)
    parts = repo_id.strip().split("/")
    if len(parts) != 2 or not all(parts):
        raise ValueError(f"Expected Hugging Face repo ID 'owner/repo', got: {repo_spec!r}")
    return base / parts[0] / parts[1]


def _has_incomplete_cache_files(model_dir: Path) -> bool:
    dl_cache = model_dir / ".cache" / "huggingface" / "download"
    if not dl_cache.is_dir():
        return False
    for _, _, files in os.walk(dl_cache):
        for fn in files:
            if fn.endswith(".incomplete"):
                return True
    return False


def is_complete_model_dir(model_dir: Path) -> bool:
    """Return True iff `model_dir` holds a complete, usable model (never a partial download)."""
    if not model_dir.is_dir():
        return False
    if (model_dir / DOWNLOADING_MARKER).is_file():
        return False
    if (model_dir / COMPLETE_MARKER).is_file():
        return True
    if _has_incomplete_cache_files(model_dir):
        return False

    has_config = (model_dir / "config.json").is_file()
    if not has_config:
        # Single-file or split GGUF model directory (no config.json required)
        for fn in os.listdir(model_dir):
            if fn.startswith("."):
                continue
            if fn.lower().endswith(".gguf"):
                try:
                    if (model_dir / fn).is_file() and (model_dir / fn).stat().st_size > 0:
                        return True
                except OSError:
                    pass
        return False

    index_path = model_dir / "model.safetensors.index.json"
    if index_path.is_file():
        try:
            index_data = json.loads(index_path.read_text(encoding="utf-8"))
            weight_map = index_data.get("weight_map")
            if isinstance(weight_map, dict) and weight_map:
                shards = set(weight_map.values())
                for shard in shards:
                    sp = model_dir / shard
                    if not sp.is_file() or sp.stat().st_size <= 0:
                        return False
                return True
        except Exception:
            return False

    # Fallback for unsharded safetensors / MLX / GGUF folders without index JSON
    for root_dir, dirs, files in os.walk(model_dir):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for fn in files:
            low = fn.lower()
            if low.endswith(WEIGHT_EXTENSIONS):
                try:
                    if os.path.getsize(os.path.join(root_dir, fn)) > 0:
                        return True
                except OSError:
                    pass
    return False


def _emit(json_mode: bool, payload: dict) -> None:
    if json_mode:
        print(json.dumps(payload), flush=True)


def _write_json_atomic(path: Path, data: dict) -> None:
    tmp = path.with_name(f"{path.name}.tmp.{os.getpid()}")
    tmp.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def _should_ignore(rel_path: str) -> bool:
    name = os.path.basename(rel_path)
    if name.startswith(".") or rel_path.startswith("."):
        return True
    for pat in IGNORE_PATTERNS:
        if fnmatch.fnmatch(name, pat) or fnmatch.fnmatch(rel_path, pat):
            return True
    return False


def _downloaded_bytes(out_dir: Path) -> int:
    """Count real downloaded bytes on disk (finished files + allocated bytes in .incomplete files)."""
    total = 0
    if not out_dir.is_dir():
        return 0
    for root_dir, dirs, files in os.walk(out_dir):
        rel = os.path.relpath(root_dir, out_dir)
        in_cache = rel == ".cache" or rel.startswith(".cache" + os.sep)
        if not in_cache:
            # Skip hidden directories except .cache (where hf stores .incomplete files)
            dirs[:] = [d for d in dirs if not d.startswith(".") or d == ".cache"]
        for fn in files:
            if fn.startswith(".flint-") or fn == ".DS_Store":
                continue
            fp = os.path.join(root_dir, fn)
            try:
                st = os.stat(fp)
            except OSError:
                continue
            if in_cache:
                if fn.endswith(".incomplete"):
                    # Guard against sparse preallocation by taking allocated blocks * 512
                    allocated = st.st_blocks * 512 if st.st_blocks > 0 else st.st_size
                    total += min(st.st_size, allocated)
            else:
                total += st.st_size
    return total


def _is_fatal_error(msg: str) -> bool:
    low = msg.lower()
    return any(tok in low for tok in _FATAL_ERROR_SUBSTRINGS)


def _summarize_error(lines: list[str], fallback: str) -> str:
    for line in reversed(lines):
        cleaned = line.strip()
        if not cleaned:
            continue
        if cleaned.startswith("Traceback") or cleaned.startswith("File \""):
            continue
        return cleaned[:240]
    return fallback


def _cleanup_orphan_incomplete_files(out_dir: Path) -> None:
    dl_cache = out_dir / ".cache" / "huggingface" / "download"
    if not dl_cache.is_dir():
        return
    for root_dir, _, files in os.walk(dl_cache):
        for fn in files:
            if fn.endswith(".incomplete"):
                try:
                    os.unlink(os.path.join(root_dir, fn))
                except OSError:
                    pass


def _verify_expected_files(out_dir: Path, expected: dict[str, int]) -> tuple[bool, str]:
    if not expected:
        if _has_incomplete_cache_files(out_dir):
            return False, "Incomplete transfer files still present"
        if is_complete_model_dir(out_dir):
            return True, ""
        return False, "Model files are incomplete"

    missing: list[str] = []
    truncated: list[str] = []
    for rel, exp_size in expected.items():
        fp = out_dir / rel
        if not fp.is_file():
            missing.append(rel)
            continue
        try:
            actual = fp.stat().st_size
        except OSError:
            missing.append(rel)
            continue
        if exp_size > 0 and actual < exp_size:
            truncated.append(f"{rel} ({actual}/{exp_size} B)")
    if missing:
        return False, f"Missing {len(missing)} file(s), e.g. {missing[0]}"
    if truncated:
        return False, f"Truncated {len(truncated)} file(s), e.g. {truncated[0]}"
    # All expected files are verified complete on disk; sweep any orphaned .incomplete
    # files left behind by earlier interrupted/paused transfers.
    _cleanup_orphan_incomplete_files(out_dir)
    return True, ""


def _write_downloading_marker(
    out_dir: Path, repo_id: str, total_bytes: int, file_filter: str | None = None
) -> None:
    marker_path = out_dir / DOWNLOADING_MARKER
    started_at = int(time.time())
    existing_total = 0
    existing_filter = None
    if marker_path.is_file():
        try:
            old = json.loads(marker_path.read_text(encoding="utf-8"))
            if isinstance(old, dict):
                started_at = int(old.get("started_at") or started_at)
                existing_total = int(old.get("total_bytes") or 0)
                existing_filter = old.get("file_filter")
        except Exception:
            pass
    payload: dict = {
        "repo": repo_id,
        "total_bytes": max(total_bytes, existing_total),
        "started_at": started_at,
        "updated_at": int(time.time()),
    }
    effective_filter = file_filter or existing_filter
    if effective_filter:
        payload["file_filter"] = effective_filter
    _write_json_atomic(marker_path, payload)


def _read_saved_file_filter(out_dir: Path) -> str | None:
    marker_path = out_dir / DOWNLOADING_MARKER
    if not marker_path.is_file():
        return None
    try:
        old = json.loads(marker_path.read_text(encoding="utf-8"))
        if isinstance(old, dict) and isinstance(old.get("file_filter"), str) and old["file_filter"].strip():
            return old["file_filter"].strip()
    except Exception:
        pass
    return None


def _matches_file_filter(rel_path: str, file_filter: str) -> bool:
    base = os.path.basename(rel_path)
    if rel_path == file_filter or base == file_filter:
        return True
    if fnmatch.fnmatch(rel_path, file_filter) or fnmatch.fnmatch(base, file_filter):
        return True
    low_f = file_filter.lower()
    low_b = base.lower()
    if not low_f.endswith(".gguf") and low_b.endswith(".gguf") and low_f in low_b:
        return True
    return False


def download_repo(
    repo_spec: str,
    dest: Path | None = None,
    json_mode: bool = False,
    max_workers: int = 8,
) -> Path:
    if json_mode:
        os.environ["HF_HUB_DISABLE_PROGRESS_BARS"] = "1"
        os.environ["HF_XET_DISABLE_PROGRESS_BARS"] = "1"
        os.environ["TQDM_DISABLE"] = "1"

    from huggingface_hub import HfApi

    repo_id, file_filter = split_repo_spec(repo_spec)
    out_dir = dest or target_dir_for(repo_id)
    if not file_filter:
        file_filter = _read_saved_file_filter(out_dir)

    stop_requested = threading.Event()
    active_proc_lock = threading.Lock()
    active_proc: list[subprocess.Popen | None] = [None]

    def _terminate_child() -> None:
        with active_proc_lock:
            p = active_proc[0]
        if p is not None and p.poll() is None:
            try:
                p.terminate()
            except OSError:
                pass
            try:
                p.wait(timeout=3.0)
            except subprocess.TimeoutExpired:
                try:
                    p.kill()
                except OSError:
                    pass

    def _handle_signal(signum: int, _frame) -> None:
        stop_requested.set()
        _terminate_child()

    prev_sigterm = signal.signal(signal.SIGTERM, _handle_signal)
    prev_sigint = signal.signal(signal.SIGINT, _handle_signal)

    def _sleep_retry(wait_s: int, attempt: int, total_bytes: int, reason: str) -> bool:
        """Sleep with 1s countdown updates; returns False if interrupted by pause/cancel."""
        max_attempts = len(RETRY_BACKOFF_SECONDS)
        for rem in range(wait_s, 0, -1):
            if stop_requested.is_set():
                return False
            cur = _downloaded_bytes(out_dir)
            pct = min(99.9, (100.0 * cur / total_bytes)) if total_bytes > 0 else 0.0
            msg = f"Connection interrupted — retrying in {rem}s…"
            _emit(
                json_mode,
                {
                    "event": "retrying",
                    "repo": repo_id,
                    "attempt": attempt,
                    "max_attempts": max_attempts,
                    "wait_seconds": rem,
                    "downloaded_bytes": cur,
                    "total_bytes": total_bytes,
                    "pct": round(pct, 1),
                    "message": msg,
                    "detail": reason,
                },
            )
            if not json_mode and rem == wait_s:
                print(f"[flint] {msg} (attempt {attempt}/{max_attempts})", file=sys.stderr, flush=True)
            deadline = time.monotonic() + 1.0
            while time.monotonic() < deadline:
                if stop_requested.is_set():
                    return False
                time.sleep(min(0.2, max(0.01, deadline - time.monotonic())))
        return not stop_requested.is_set()

    try:
        # 1. Resolve repo metadata (with retry on transient network drops)
        api = HfApi()
        _emit(json_mode, {"event": "resolving", "repo": repo_id, "dest": str(out_dir)})
        info = None
        for attempt_idx, wait_s in enumerate(RETRY_BACKOFF_SECONDS, start=1):
            if stop_requested.is_set():
                raise KeyboardInterrupt()
            try:
                info = api.model_info(repo_id, files_metadata=True)
                break
            except Exception as exc:
                err_str = str(exc)
                if _is_fatal_error(err_str) or attempt_idx >= len(RETRY_BACKOFF_SECONDS):
                    raise
                if not _sleep_retry(wait_s, attempt_idx, 0, err_str):
                    raise KeyboardInterrupt()

        expected_files: dict[str, int] = {}
        for s in (getattr(info, "siblings", None) or []):
            rfn = getattr(s, "rfilename", None)
            if not rfn or _should_ignore(rfn):
                continue
            if file_filter and not _matches_file_filter(rfn, file_filter):
                continue
            expected_files[rfn] = int(getattr(s, "size", 0) or 0)

        if file_filter and not expected_files:
            raise ValueError(f"No file matching {file_filter!r} found in {repo_id}")

        total_bytes = sum(expected_files.values())
        total_files = len(expected_files)

        # Repo verified on Hub: now create target dir and mark download in-progress.
        out_dir.mkdir(parents=True, exist_ok=True)
        complete_marker = out_dir / COMPLETE_MARKER
        if complete_marker.exists():
            try:
                complete_marker.unlink()
            except OSError:
                pass
        _write_downloading_marker(out_dir, repo_id, total_bytes=total_bytes, file_filter=file_filter)

        already = _downloaded_bytes(out_dir)
        start_pct = min(99.9, (100.0 * already / total_bytes)) if total_bytes > 0 else 0.0
        _emit(
            json_mode,
            {
                "event": "start",
                "repo": repo_id,
                "dest": str(out_dir),
                "downloaded_bytes": already,
                "total_bytes": total_bytes,
                "total_files": total_files,
                "pct": round(start_pct, 1),
            },
        )

        if not json_mode:
            gb = total_bytes / (1024**3)
            if already > 0:
                have_gb = already / (1024**3)
                print(
                    f"Resuming {repo_id} ({have_gb:.2f} / {gb:.2f} GiB, {total_files} files) -> {out_dir}",
                    flush=True,
                )
            else:
                print(f"Downloading {repo_id} ({gb:.2f} GiB, {total_files} files) -> {out_dir}", flush=True)

        # The worker runs snapshot_download and reports the bytes hf_xet receives.
        hf_cmd = [
            sys.executable,
            "-B",
            "-u",
            os.path.abspath(__file__),
            "--worker",
            repo_id,
            "--dest",
            str(out_dir),
            "--workers",
            str(max_workers),
        ]
        if file_filter:
            for rel in sorted(expected_files):
                hf_cmd.extend(["--allow-pattern", rel])
        if json_mode:
            hf_cmd.append("--json")

        child_env = os.environ.copy()
        # High-performance mode opens ~100 parallel range requests; on a normal
        # connection each one crawls and no file reaches disk for many minutes.
        child_env.pop("HF_XET_HIGH_PERFORMANCE", None)
        child_env["PYTHONDONTWRITEBYTECODE"] = "1"
        child_env["PYTHONUNBUFFERED"] = "1"
        if json_mode:
            child_env["HF_HUB_DISABLE_PROGRESS_BARS"] = "1"
            child_env["HF_XET_DISABLE_PROGRESS_BARS"] = "1"
            child_env["TQDM_DISABLE"] = "1"

        # 2. Run `hf download` with live progress monitoring + automatic retry on network drops
        monitor_paused = threading.Event()
        monitor_stop = threading.Event()
        # Bytes on disk when the current attempt started, and bytes the worker
        # has received from the network since then.
        attempt_base = [already]
        attempt_net = [0]

        def _progress_bytes() -> int:
            on_disk = _downloaded_bytes(out_dir)
            return max(on_disk, min(total_bytes, attempt_base[0] + attempt_net[0]) if total_bytes > 0 else on_disk)

        def _monitor() -> None:
            t_prev = time.monotonic()
            b_prev = _progress_bytes()
            ema_speed = 0.0
            while not monitor_stop.wait(0.55):
                if monitor_paused.is_set() or stop_requested.is_set():
                    t_prev = time.monotonic()
                    b_prev = _progress_bytes()
                    ema_speed = 0.0
                    continue
                now = time.monotonic()
                cur = _progress_bytes()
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

        retry_attempt = 0
        last_error = "Download interrupted"
        try:
            while True:
                if stop_requested.is_set():
                    raise KeyboardInterrupt()

                bytes_before = _downloaded_bytes(out_dir)
                attempt_base[0] = bytes_before
                attempt_net[0] = 0
                tail_lines: deque[str] = deque(maxlen=60)
                monitor_paused.clear()

                if json_mode:
                    proc = subprocess.Popen(
                        hf_cmd,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,
                        text=True,
                        encoding="utf-8",
                        errors="replace",
                        env=child_env,
                    )
                else:
                    proc = subprocess.Popen(
                        hf_cmd,
                        env=child_env,
                    )

                with active_proc_lock:
                    active_proc[0] = proc

                if json_mode and proc.stdout is not None:
                    for raw_line in proc.stdout:
                        if raw_line.startswith(WORKER_PROGRESS_PREFIX):
                            try:
                                attempt_net[0] = int(raw_line[len(WORKER_PROGRESS_PREFIX):].strip())
                            except ValueError:
                                pass
                            continue
                        tail_lines.append(raw_line)
                    proc.stdout.close()

                rc = proc.wait()
                with active_proc_lock:
                    active_proc[0] = None

                if stop_requested.is_set():
                    raise KeyboardInterrupt()

                if rc == 0:
                    ok, verify_reason = _verify_expected_files(out_dir, expected_files)
                    if ok:
                        break
                    last_error = verify_reason
                else:
                    last_error = _summarize_error(list(tail_lines), f"hf download exited ({rc})")

                if _is_fatal_error(last_error):
                    raise RuntimeError(last_error)

                bytes_after = _downloaded_bytes(out_dir)
                if bytes_after > bytes_before or attempt_net[0] > 0:
                    # Forward progress happened before network dropped; reset backoff window.
                    retry_attempt = 0

                retry_attempt += 1
                if retry_attempt > len(RETRY_BACKOFF_SECONDS):
                    raise RuntimeError(f"Download paused after network retries: {last_error}")

                wait_s = RETRY_BACKOFF_SECONDS[retry_attempt - 1]
                monitor_paused.set()
                if not _sleep_retry(wait_s, retry_attempt, total_bytes, last_error):
                    raise KeyboardInterrupt()
        finally:
            monitor_stop.set()
            if json_mode:
                mon.join(timeout=2.0)

        # 3. Verified complete: swap marker atomically
        final_bytes = _downloaded_bytes(out_dir)
        _write_json_atomic(
            complete_marker,
            {
                "repo": repo_id,
                "completed_at": int(time.time()),
                "total_bytes": max(total_bytes, final_bytes),
                "total_files": total_files,
            },
        )
        downloading_marker = out_dir / DOWNLOADING_MARKER
        if downloading_marker.exists():
            try:
                downloading_marker.unlink()
            except OSError:
                pass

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
    finally:
        _terminate_child()
        signal.signal(signal.SIGTERM, prev_sigterm)
        signal.signal(signal.SIGINT, prev_sigint)


def _run_worker(
    repo_id: str,
    dest: Path,
    max_workers: int,
    json_mode: bool,
    allow_patterns: list[str] | None = None,
) -> int:
    """Download `repo_id` into `dest`, printing the bytes hf_xet has received.

    The parent reads `WORKER_PROGRESS_PREFIX <bytes>` lines from stdout. Without
    --json, the usual Hugging Face progress bars show instead.
    """
    from huggingface_hub import snapshot_download

    tqdm_class = None
    reporter = None
    if json_mode:
        from tqdm import tqdm as _base_tqdm

        received = [0]
        lock = threading.Lock()

        class _ByteCounter(_base_tqdm):
            """Silent bar that counts snapshot_download's network-transfer bytes."""

            def __init__(self, *args, **kwargs):
                self._is_transfer = (kwargs.get("desc") or "") == "Downloading bytes"
                kwargs["disable"] = True
                super().__init__(*args, **kwargs)

            def update(self, n=1):
                if self._is_transfer and n:
                    with lock:
                        received[0] += int(n)

        def _report() -> None:
            last = -1
            while True:
                time.sleep(0.5)
                with lock:
                    cur = received[0]
                if cur != last:
                    print(f"{WORKER_PROGRESS_PREFIX}{cur}", flush=True)
                    last = cur

        tqdm_class = _ByteCounter
        reporter = threading.Thread(target=_report, daemon=True)
        reporter.start()

    kwargs: dict = {
        "local_dir": str(dest),
        "max_workers": max_workers,
        "ignore_patterns": IGNORE_PATTERNS,
        "tqdm_class": tqdm_class,
    }
    if allow_patterns:
        kwargs["allow_patterns"] = allow_patterns
    snapshot_download(repo_id, **kwargs)
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fast Hugging Face downloader for Flint (hf_xet)")
    parser.add_argument("repo_id", help="Hugging Face repo ID (owner/repo or owner/repo:file.gguf)")
    parser.add_argument("--dest", type=Path, default=None, help="Destination directory")
    parser.add_argument("--json", action="store_true", help="Emit JSON-lines progress")
    parser.add_argument("--workers", type=int, default=8, help="Concurrent download workers")
    parser.add_argument("--allow-pattern", action="append", default=None, help=argparse.SUPPRESS)
    parser.add_argument("--worker", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if args.worker:
        return _run_worker(
            args.repo_id,
            args.dest,
            args.workers,
            json_mode=args.json,
            allow_patterns=args.allow_pattern,
        )
    repo_clean, _ = split_repo_spec(args.repo_id)
    try:
        download_repo(args.repo_id, dest=args.dest, json_mode=args.json, max_workers=args.workers)
        return 0
    except KeyboardInterrupt:
        _emit(args.json, {"event": "paused", "repo": repo_clean})
        return 130
    except Exception as exc:
        raw_msg = str(exc).strip()
        first_line = next((l.strip() for l in raw_msg.splitlines() if l.strip()), raw_msg)
        _emit(args.json, {"event": "error", "repo": repo_clean, "message": first_line[:240]})
        if not args.json:
            print(f"flint download error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
