#!/usr/bin/env python3
"""
Unified Flint CLI entrypoint:
  flint serve ...            Run the local Metal 4 server
  flint download <owner/repo> Fast hf-xet download into ~/.flint/models/
  flint models               List locally downloaded models
  flint setup [opencode|pi|all] Configure OpenCode & Pi automatically
  flint opencode|pi|claude|codex|hermes  Launch coding agent against running Flint server
  flint app                  Open Flint.app in the macOS menu bar
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from flint import download as dl
from flint import integrations as integ


def _cmd_setup(argv: list[str]) -> int:
    p = argparse.ArgumentParser(prog="flint setup", description="Configure OpenCode, Pi, and/or T3 Code for Flint")
    p.add_argument("target", nargs="?", default="all", choices=["all", "opencode", "pi", "t3code", "status"])
    p.add_argument("--port", type=int, default=8000)
    p.add_argument("--api-key", default="1234")
    p.add_argument("--models-dir", type=Path, action="append", default=None)
    p.add_argument("--set-default", action="store_true", help="Set Flint as OpenCode's default model")
    p.add_argument("--json", action="store_true")
    args = p.parse_args(argv)

    if args.target == "status":
        st = integ.integration_status()
        if args.json:
            print(json.dumps(st))
        else:
            for k, v in st.items():
                print(f"{k:10s}: {v}")
        return 0

    models = integ.discover_models(args.models_dir)
    results = []
    if args.target in ("all", "opencode"):
        results.append(integ.setup_opencode(port=args.port, api_key=args.api_key, models=models, set_default=args.set_default))
    if args.target in ("all", "pi"):
        results.append(integ.setup_pi(port=args.port, api_key=args.api_key, models=models))
    if args.target == "t3code" or (args.target == "all" and integ.integration_status()["t3code"]["installed"]):
        results.append(integ.setup_t3code(port=args.port, api_key=args.api_key, models=models))

    if args.json:
        print(json.dumps({"ok": True, "results": results}))
    else:
        for r in results:
            print(f"Configured {r['client']} -> {r['path']} ({len(r['models'])} models)")
            if r.get("backup"):
                print(f"  backup: {r['backup']}")
    return 0


def _cmd_models(argv: list[str]) -> int:
    p = argparse.ArgumentParser(prog="flint models", description="List local Flint models")
    p.add_argument("--models-dir", type=Path, action="append", default=None)
    p.add_argument("--json", action="store_true")
    args = p.parse_args(argv)

    dirs = args.models_dir or [dl.default_models_root()]
    items = []
    for root in dirs:
        if not root.is_dir():
            continue
        for entry in sorted(root.iterdir()):
            if not entry.is_dir() or entry.name.startswith(".") or entry.name.startswith("_"):
                continue
            if dl.is_complete_model_dir(entry):
                items.append({"id": f"local/{entry.name}", "path": str(entry)})
            elif not (entry / "config.json").is_file() and not (entry / ".flint-downloading.json").is_file():
                for sub in sorted(entry.iterdir()):
                    if sub.is_dir() and dl.is_complete_model_dir(sub):
                        items.append({"id": f"{entry.name}/{sub.name}", "path": str(sub)})
    if args.json:
        print(json.dumps(items))
    else:
        if not items:
            print(f"No local models in {dirs[0]}.")
            print("Run: flint download latentmode/Qwen4-35B-A3B-Q4X-min")
        for it in items:
            print(f"  {it['id']}  ({it['path']})")
    return 0


def _cmd_catalog(argv: list[str]) -> int:
    import urllib.request

    p = argparse.ArgumentParser(prog="flint catalog", description="List public LatentMode models on Hugging Face")
    p.add_argument("--author", default="latentmode")
    p.add_argument("--json", action="store_true")
    args = p.parse_args(argv)

    url = f"https://huggingface.co/api/models?author={args.author}&sort=lastModified&direction=-1"
    req = urllib.request.Request(url, headers={"User-Agent": "flint-cli"})
    with urllib.request.urlopen(req, timeout=10) as resp:
        raw = json.loads(resp.read().decode("utf-8"))
    models = [
        {"id": m["id"], "downloads": int(m.get("downloads") or 0)}
        for m in raw
        if m.get("id") and not m.get("private")
    ]
    if args.json:
        print(json.dumps(models))
    else:
        for m in models:
            print(f"  {m['id']}")
        if models:
            print(f"\nDownload any model with:\n  flint download {models[0]['id']}")
    return 0


def _cmd_app(_: list[str]) -> int:
    candidates = [
        Path("/Applications/Flint.app"),
        Path.home() / "Applications" / "Flint.app",
    ]
    for app in candidates:
        if app.exists():
            return subprocess.call(["open", str(app)])
    print("Flint.app not found in /Applications. Install via: brew install --cask latentmode/tap/flint", file=sys.stderr)
    return 1


def _print_help() -> None:
    print(
        """Flint — Apple Silicon (M3–M6) Metal 4 inference engine for Qwen4-35B-A3B

Usage:
  flint serve [options]             Serve a model (auto-downloads from Hugging Face)
  flint download <owner/repo>       Fast hf-xet download into ~/.flint/models/
  flint catalog                     List public LatentMode models on Hugging Face
  flint models                      List locally downloaded models
  flint setup [all|opencode|pi|t3code] Configure OpenCode, Pi, and T3 Code for Flint
  flint opencode [--port PORT]      Launch OpenCode connected to the running server
  flint pi [--port PORT]            Launch Pi connected to the running server
  flint claude|codex|hermes         Launch other coding agents against Flint
  flint app                         Open Flint.app in the macOS status bar

Quick start:
  flint serve --model latentmode/Qwen4-35B-A3B-Q4X-min \\
              --draft-model RadixArk/Qwen4-35B-A3B-Dflash2 --max-memory 35G
  flint setup all
  flint opencode
"""
    )


def _read_gguf_header(model_path: Path) -> tuple[str, int, int] | None:
    """Read (general.architecture, embedding_length, expert_count) from a GGUF file or folder."""
    import struct

    if model_path.is_dir():
        cands = [
            f for f in model_path.iterdir()
            if f.is_file()
            and f.suffix.lower() == ".gguf"
            and "mmproj" not in f.name.lower()
            and "imatrix" not in f.name.lower()
        ]
        if not cands:
            return None
        gguf_file = max(cands, key=lambda f: f.stat().st_size)
    elif model_path.is_file() and model_path.suffix.lower() == ".gguf":
        gguf_file = model_path
    else:
        return None

    try:
        data = gguf_file.open("rb").read(262_144)
    except OSError:
        return None
    if len(data) < 24 or data[:4] != b"GGUF":
        return None

    pos = 4
    scalar_sizes = {0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8}

    def read_u32() -> int | None:
        nonlocal pos
        if pos + 4 > len(data):
            return None
        val = struct.unpack_from("<I", data, pos)[0]
        pos += 4
        return val

    def read_u64() -> int | None:
        nonlocal pos
        if pos + 8 > len(data):
            return None
        val = struct.unpack_from("<Q", data, pos)[0]
        pos += 8
        return val

    def read_str() -> str | None:
        nonlocal pos
        n = read_u64()
        if n is None or n > 65_536 or pos + n > len(data):
            return None
        s = data[pos : pos + n].decode("utf-8", errors="replace")
        pos += n
        return s

    def skip_val(t: int) -> bool:
        nonlocal pos
        if t in scalar_sizes:
            sz = scalar_sizes[t]
            if pos + sz > len(data):
                return False
            pos += sz
            return True
        if t == 8:
            n = read_u64()
            if n is None or pos + n > len(data):
                return False
            pos += n
            return True
        if t == 9:
            et = read_u32()
            cnt = read_u64()
            if et is None or cnt is None or cnt > 2048:
                return False
            if et in scalar_sizes:
                tot = cnt * scalar_sizes[et]
                if pos + tot > len(data):
                    return False
                pos += tot
                return True
            for _ in range(cnt):
                if not skip_val(et):
                    return False
            return True
        return False

    if read_u32() is None or read_u64() is None:
        return None
    n_kv = read_u64()
    if n_kv is None:
        return None

    arch = ""
    emb = 0
    experts = 0
    for _ in range(min(n_kv, 256)):
        key = read_str()
        vtype = read_u32()
        if key is None or vtype is None:
            break
        if key == "general.architecture" and vtype == 8:
            val = read_str()
            if val is None:
                break
            arch = val.lower()
        elif key.endswith(".embedding_length"):
            if vtype in (4, 5):
                v = read_u32()
                if v is None:
                    break
                emb = v
            elif vtype in (10, 11):
                v = read_u64()
                if v is None:
                    break
                emb = v
            elif not skip_val(vtype):
                break
        elif key.endswith(".expert_count"):
            if vtype in (4, 5):
                v = read_u32()
                if v is None:
                    break
                experts = v
            elif vtype in (10, 11):
                v = read_u64()
                if v is None:
                    break
                experts = v
            elif not skip_val(vtype):
                break
        else:
            if not skip_val(vtype):
                break
    return (arch, emb, experts) if arch else None


def _draft_repo_for_model(model_ref: str, model_dir: Path | None) -> str | None:
    """Infer the matching DFlash2 drafter repository for a model family."""
    hint = f"{model_ref} {model_dir or ''}".lower()
    if "hemmingway" in hint or "hemingway" in hint:
        return "latentmode/Hemmingway-1.5-Unlocked-DFlash2"
    if model_dir is not None and model_dir.exists():
        cfg_path = model_dir / "config.json" if model_dir.is_dir() else None
        if cfg_path is not None and cfg_path.is_file():
            try:
                cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
                text = cfg.get("text_config") if isinstance(cfg.get("text_config"), dict) else cfg
                mt = str(text.get("model_type") or cfg.get("model_type") or "").lower()
                hidden = int(text.get("hidden_size") or 0)
                if "qwen4" in mt:
                    return "incoai/Qwen3.8-Flash-Next-DFlash2" if hidden >= 3072 else "incoai/Qwen4-35B-A3B-DFlash2"
                if "inkling2" in mt:
                    return "incoai/Inkling-2-Mini-DFlash2"
                if mt == "flint":
                    return "incoai/Flint-DFlash2"
                if "qwen3_5" in mt or "qwen3_6" in mt or "qwen3_8" in mt:
                    num_experts = int(text.get("num_experts") or text.get("num_local_experts") or 0)
                    if num_experts <= 0:
                        return "incoai/Qwen3.8-27B-DFlash2"
                    if hidden >= 3072:
                        return "incoai/Ornith-1.5-122B-DFlash2"
                    return "incoai/Qwen3.6-35B-A3B-DFlash2"
            except Exception:
                pass
        gguf = _read_gguf_header(model_dir)
        if gguf is not None:
            arch, emb, _ = gguf
            if arch == "qwen35":
                return "incoai/Qwen3.8-27B-DFlash2"
            if arch == "qwen35moe":
                return "incoai/Ornith-1.5-122B-DFlash2" if emb >= 3072 else "incoai/Qwen3.6-35B-A3B-DFlash2"
            if arch == "qwen4exp":
                return "incoai/Qwen3.8-Flash-Next-DFlash2" if emb >= 3072 else "incoai/Qwen4-35B-A3B-DFlash2"
            if arch in ("inkling2", "inkling2_loop"):
                return "incoai/Inkling-2-Mini-DFlash2"
            if arch == "flint":
                return "incoai/Flint-DFlash2"
    if "qwen4" in hint:
        return "incoai/Qwen4-35B-A3B-DFlash2"
    if any(k in hint for k in ("qwen3.8-27b", "qwen3_8-27b", "qwen3.6-27b")):
        return "incoai/Qwen3.8-27B-DFlash2"
    if "qwen3.6-35b" in hint:
        return "incoai/Qwen3.6-35B-A3B-DFlash2"
    if "flash-next" in hint:
        return "incoai/Qwen3.8-Flash-Next-DFlash2"
    if "ornith" in hint or "122b" in hint:
        return "incoai/Ornith-1.5-122B-DFlash2"
    if "inkling-2-mini" in hint or "inkling2-mini" in hint:
        return "incoai/Inkling-2-Mini-DFlash2"
    return None


def _local_draft_path(draft_repo: str, allow_family_fallback: bool = False) -> Path | None:
    try:
        cand = dl.target_dir_for(draft_repo)
        if dl.is_complete_model_dir(cand):
            return cand
    except ValueError:
        pass
    if draft_repo == "incoai/Qwen4-35B-A3B-DFlash2":
        for legacy in (
            Path.home() / ".omlx" / "dflash" / "RadixArk--Qwen4-35B-A3B-Dflash2",
            dl.default_models_root() / "RadixArk" / "Qwen4-35B-A3B-Dflash2",
        ):
            if dl.is_complete_model_dir(legacy):
                return legacy
    if allow_family_fallback and draft_repo == "latentmode/Hemmingway-1.5-Unlocked-DFlash2":
        fallback = dl.default_models_root() / "incoai" / "Qwen3.8-27B-DFlash2"
        if dl.is_complete_model_dir(fallback):
            return fallback
    return None


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if not args or args[0] in ("-h", "--help"):
        _print_help()
        return 0
    cmd, rest = args[0], args[1:]
    if cmd == "setup":
        return _cmd_setup(rest)
    if cmd == "download":
        return dl.main(rest)
    if cmd == "models":
        return _cmd_models(rest)
    if cmd == "catalog":
        return _cmd_catalog(rest)
    if cmd == "app":
        return _cmd_app(rest)
    if cmd == "serve":
        # Auto-default --kv-format nvfp4 on <=32 GB Macs for Qwen4 models when not explicitly specified.
        has_kv = any(a == "--kv-format" or a.startswith("--kv-format=") for a in rest)
        if not has_kv:
            model_arg = ""
            for i, a in enumerate(rest):
                if a in ("--model", "--model-dir") and i + 1 < len(rest):
                    model_arg += " " + rest[i + 1]
                elif a.startswith("--model=") or a.startswith("--model-dir="):
                    model_arg += " " + a.split("=", 1)[1]
            if "qwen4" in model_arg.lower():
                try:
                    mem_bytes = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
                    if mem_bytes <= 34 * (1024**3):
                        rest = [*rest, "--kv-format", "nvfp4"]
                except (ValueError, OSError, AttributeError):
                    pass
        # If the user passed --model owner/repo without --model-dir, check ~/.flint/models/owner/repo first!
        resolved_model_dir: Path | None = None
        model_ref_arg = ""
        for i, a in enumerate(rest):
            if a == "--model" and i + 1 < len(rest):
                model_ref_arg = rest[i + 1]
            elif a.startswith("--model="):
                model_ref_arg = a.split("=", 1)[1]
            elif a == "--model-dir" and i + 1 < len(rest):
                resolved_model_dir = Path(rest[i + 1]).expanduser()
            elif a.startswith("--model-dir="):
                resolved_model_dir = Path(a.split("=", 1)[1]).expanduser()

        if resolved_model_dir is None and model_ref_arg and "/" in model_ref_arg:
            try:
                local = dl.target_dir_for(model_ref_arg)
                if dl.is_complete_model_dir(local):
                    rest = [*rest, "--model-dir", str(local)]
                    resolved_model_dir = local
            except ValueError:
                pass
        if "--draft-model" in rest:
            idx = rest.index("--draft-model")
            if idx + 1 < len(rest):
                drepo = rest[idx + 1]
                if "/" in drepo and not Path(drepo).exists():
                    dlocal = _local_draft_path(drepo)
                    if dlocal is not None:
                        rest[idx + 1] = str(dlocal)
        elif not any(a.startswith("--draft-model=") for a in rest):
            auto_repo = _draft_repo_for_model(model_ref_arg, resolved_model_dir)
            if auto_repo:
                is_offline = "--offline" in rest
                dlocal = _local_draft_path(auto_repo, allow_family_fallback=is_offline)
                if dlocal is not None:
                    rest = [*rest, "--draft-model", str(dlocal)]
                elif not is_offline:
                    rest = [*rest, "--draft-model", auto_repo]
        os.chdir(ROOT)
        from install import launcher
        return launcher.main(["serve", *rest])
    if cmd in ("opencode", "pi", "claude", "codex", "hermes", "--version"):
        os.chdir(ROOT)
        from install import launcher
        return launcher.main([cmd, *rest])

    print(f"flint: unknown command {cmd!r}. Run 'flint --help'.", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
