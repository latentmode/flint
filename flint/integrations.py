#!/usr/bin/env python3
"""
Safe, idempotent setup for OpenCode and Pi to use Flint local models.
Works for any user: backs up existing configs before modifying and preserves
all existing providers, plugins, and settings.
"""
from __future__ import annotations

import json
import os
import shutil
import time
from pathlib import Path
from typing import Any

DEFAULT_MODELS = [
    {
        "id": "latentmode/Qwen4-35B-A3B-Q4X-min",
        "name": "Qwen4-35B-A3B-Q4X-min (Flint)",
        "context": 1048576,
        "output": 32768,
        "vision": True,
        "reasoning": True,
    },
]


def _backup_file(path: Path) -> Path | None:
    if not path.exists():
        return None
    stamp = time.strftime("%Y%m%d-%H%M%S")
    bak = path.with_name(f"{path.name}.bak-flint-{stamp}")
    shutil.copy2(path, bak)
    return bak


def _load_json(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    raw = path.read_text(encoding="utf-8").strip()
    if not raw:
        return {}
    data = json.loads(raw)
    if not isinstance(data, dict):
        raise ValueError(f"{path} does not contain a JSON object")
    return data


def _write_json_atomic(path: Path, data: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".flint.tmp")
    tmp.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def discover_models(models_dirs: list[Path] | None = None) -> list[dict[str, Any]]:
    """Return curated default + any locally downloaded Flint models."""
    found: dict[str, dict[str, Any]] = {m["id"]: dict(m) for m in DEFAULT_MODELS}
    dirs = models_dirs or [Path.home() / ".flint" / "models"]
    for root in dirs:
        if not root.is_dir():
            continue
        # Support both flat (ModelName/) and org/repo (owner/repo/) layouts
        candidates: list[tuple[str, Path]] = []
        for p in sorted(root.iterdir()):
            if not p.is_dir() or p.name.startswith(".") or p.name.startswith("_"):
                continue
            if (p / "config.json").is_file():
                candidates.append((f"local/{p.name}", p))
            else:
                for sub in sorted(p.iterdir()):
                    if sub.is_dir() and (sub / "config.json").is_file():
                        candidates.append((f"{p.name}/{sub.name}", sub))
        for model_id, mdir in candidates:
            # Skip draft models (DFlash2)
            low = model_id.lower()
            if "dflash" in low:
                continue
            # Prefer canonical HF ID if folder matches known curated repo
            if model_id == "local/Qwen4-35B-A3B-Q4X-min":
                model_id = "latentmode/Qwen4-35B-A3B-Q4X-min"
            elif model_id == "local/Qwen4-35B-A3B-Q4X-min-heretic":
                model_id = "latentmode/Qwen4-35B-A3B-Q4X-min-heretic"
            elif model_id == "local/Qwen4-35B-A3B-oQ3e-mtp-coherent":
                model_id = "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent"
            elif model_id == "local/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic":
                model_id = "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic"
            if model_id not in found:
                short = model_id.split("/")[-1]
                found[model_id] = {
                    "id": model_id,
                    "name": f"{short} (Flint)",
                    "context": 1048576,
                    "output": 32768,
                    "vision": True,
                    "reasoning": True,
                }
    return list(found.values())


def opencode_config_path() -> Path:
    return Path.home() / ".config" / "opencode" / "opencode.json"


def pi_models_path() -> Path:
    return Path.home() / ".pi" / "agent" / "models.json"


def t3code_config_path() -> Path:
    home = os.environ.get("T3CODE_HOME", "").strip()
    base = Path(home).expanduser() if home else (Path.home() / ".t3")
    return base / "userdata" / "settings.json"


def _has_bin(name: str, extra: list[Path] | None = None) -> bool:
    if shutil.which(name):
        return True
    for p in extra or []:
        if p.is_file() and os.access(p, os.X_OK):
            return True
    return False


def _t3code_app_installed() -> bool:
    app_dirs = [Path("/Applications"), Path.home() / "Applications"]
    for d in app_dirs:
        if not d.is_dir():
            continue
        for entry in d.iterdir():
            low = entry.name.lower()
            if entry.suffix == ".app" and ("t3 code" in low or low == "t3code.app"):
                return True
    return False


def setup_opencode(
    port: int = 8000,
    api_key: str = "1234",
    models: list[dict[str, Any]] | None = None,
    set_default: bool = False,
) -> dict[str, Any]:
    path = opencode_config_path()
    backup = _backup_file(path)
    cfg = _load_json(path)
    if "$schema" not in cfg:
        cfg["$schema"] = "https://opencode.ai/config.json"

    providers = cfg.setdefault("provider", {})
    if not isinstance(providers, dict):
        providers = {}
        cfg["provider"] = providers

    model_list = models or discover_models()
    model_map: dict[str, Any] = {}
    for m in model_list:
        inputs = ["text", "image"] if m.get("vision", True) else ["text"]
        model_map[m["id"]] = {
            "name": m["name"],
            "modalities": {"input": inputs, "output": ["text"]},
            "attachment": bool(m.get("vision", True)),
            "reasoning": bool(m.get("reasoning", True)),
            "temperature": True,
            "tool_call": True,
            "limit": {
                "context": int(m.get("context", 1048576)),
                "output": int(m.get("output", 32768)),
            },
        }

    providers["flint"] = {
        "npm": "@ai-sdk/openai-compatible",
        "name": "Flint (local)",
        "options": {
            "baseURL": f"http://127.0.0.1:{port}/v1",
            "apiKey": api_key,
            "chunkTimeout": 900000,
            "timeout": False,
        },
        "models": model_map,
    }

    if set_default and model_list:
        cfg["model"] = f"flint/{model_list[0]['id']}"

    _write_json_atomic(path, cfg)
    return {
        "client": "opencode",
        "path": str(path),
        "backup": str(backup) if backup else None,
        "models": [m["id"] for m in model_list],
        "baseURL": f"http://127.0.0.1:{port}/v1",
    }


def setup_pi(
    port: int = 8000,
    api_key: str = "1234",
    models: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    path = pi_models_path()
    backup = _backup_file(path)
    cfg = _load_json(path)

    providers = cfg.setdefault("providers", {})
    if not isinstance(providers, dict):
        providers = {}
        cfg["providers"] = providers

    model_list = models or discover_models()
    pi_models = []
    for m in model_list:
        inputs = ["text", "image"] if m.get("vision", True) else ["text"]
        pi_models.append(
            {
                "id": m["id"],
                "name": m["name"],
                "reasoning": bool(m.get("reasoning", True)),
                "input": inputs,
                "contextWindow": int(m.get("context", 1048576)),
                "maxTokens": int(m.get("output", 32768)),
                "cost": {
                    "input": 0,
                    "output": 0,
                    "cacheRead": 0,
                    "cacheWrite": 0,
                },
            }
        )

    providers["flint"] = {
        "baseUrl": f"http://127.0.0.1:{port}/v1",
        "api": "openai-completions",
        "apiKey": api_key,
        "compat": {
            "supportsDeveloperRole": False,
            "supportsReasoningEffort": True,
            "thinkingFormat": "qwen",
            "maxTokensField": "max_tokens",
        },
        "models": pi_models,
    }

    _write_json_atomic(path, cfg)
    return {
        "client": "pi",
        "path": str(path),
        "backup": str(backup) if backup else None,
        "models": [m["id"] for m in model_list],
        "baseUrl": f"http://127.0.0.1:{port}/v1",
    }


def setup_t3code(
    port: int = 8000,
    api_key: str = "1234",
    models: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    path = t3code_config_path()
    backup = _backup_file(path)
    cfg = _load_json(path)
    model_list = models or discover_models()
    primary_model = model_list[0]["id"] if model_list else DEFAULT_MODELS[0]["id"]

    # 1. Native OpenAI-compatible text generator for T3 Code (titles, commits, review)
    text_gens = cfg.setdefault("textGenerators", {})
    if not isinstance(text_gens, dict):
        text_gens = {}
        cfg["textGenerators"] = text_gens
    text_gens["flint"] = {
        "kind": "openaiCompatible",
        "label": "Flint (local)",
        "baseUrl": f"http://127.0.0.1:{port}/v1",
        "apiKey": api_key,
        "enabled": True,
    }

    # 2. Dedicated Flint provider instance (uses Flint's native Anthropic Messages API /v1/messages)
    instances = cfg.setdefault("providerInstances", {})
    if not isinstance(instances, dict):
        instances = {}
        cfg["providerInstances"] = instances

    custom_models = [
        {"slug": m["id"], "name": m["name"]}
        for m in model_list
    ]
    existing_flint = instances.get("flint") if isinstance(instances.get("flint"), dict) else {}
    existing_cfg = existing_flint.get("config") if isinstance(existing_flint.get("config"), dict) else {}
    flint_cfg = dict(existing_cfg)
    flint_cfg["customModels"] = custom_models

    instances["flint"] = {
        **existing_flint,
        "driver": "claudeAgent",
        "displayName": "Flint (local)",
        "enabled": True,
        "environment": [
            {"name": "ANTHROPIC_BASE_URL", "value": f"http://127.0.0.1:{port}", "sensitive": False},
            {"name": "ANTHROPIC_AUTH_TOKEN", "value": api_key, "sensitive": False},
            {"name": "ANTHROPIC_API_KEY", "value": api_key, "sensitive": False},
            {"name": "ANTHROPIC_MODEL", "value": primary_model, "sensitive": False},
        ],
        "config": flint_cfg,
    }

    # 3. Also bridge OpenCode and Pi providers inside T3 Code if installed locally
    if _has_bin("opencode", [Path.home() / ".opencode/bin/opencode", Path("/opt/homebrew/bin/opencode")]):
        setup_opencode(port=port, api_key=api_key, models=model_list)
        oc_inst = instances.get("opencode") if isinstance(instances.get("opencode"), dict) else {}
        instances["opencode"] = {**oc_inst, "driver": "opencode", "enabled": True}

    if _has_bin("pi", [Path.home() / ".local/bin/pi", Path("/opt/homebrew/bin/pi")]):
        setup_pi(port=port, api_key=api_key, models=model_list)
        pi_inst = instances.get("pi") if isinstance(instances.get("pi"), dict) else {}
        instances["pi"] = {**pi_inst, "driver": "pi", "enabled": True}

    _write_json_atomic(path, cfg)
    return {
        "client": "t3code",
        "path": str(path),
        "backup": str(backup) if backup else None,
        "models": [m["id"] for m in model_list],
        "baseUrl": f"http://127.0.0.1:{port}/v1",
    }


def integration_status() -> dict[str, Any]:
    oc_path = opencode_config_path()
    pi_path = pi_models_path()
    t3_path = t3code_config_path()

    oc_configured = False
    try:
        oc_configured = "flint" in _load_json(oc_path).get("provider", {})
    except Exception:
        pass

    pi_configured = False
    try:
        pi_configured = "flint" in _load_json(pi_path).get("providers", {})
    except Exception:
        pass

    t3_configured = False
    try:
        t3_cfg = _load_json(t3_path)
        t3_configured = (
            "flint" in (t3_cfg.get("providerInstances") or {})
            or "flint" in (t3_cfg.get("textGenerators") or {})
        )
    except Exception:
        pass

    t3_installed = (
        _t3code_app_installed()
        or _has_bin("t3", [Path.home() / ".local/bin/t3", Path("/opt/homebrew/bin/t3")])
        or _has_bin("t3code", [Path.home() / ".local/bin/t3code", Path("/opt/homebrew/bin/t3code")])
        or t3_path.parent.exists()
    )

    return {
        "opencode": {
            "installed": _has_bin("opencode", [Path.home() / ".opencode/bin/opencode", Path("/opt/homebrew/bin/opencode")]),
            "configured": oc_configured,
            "config_path": str(oc_path),
        },
        "pi": {
            "installed": _has_bin("pi", [Path.home() / ".local/bin/pi", Path("/opt/homebrew/bin/pi")]),
            "configured": pi_configured,
            "config_path": str(pi_path),
        },
        "t3code": {
            "installed": t3_installed,
            "configured": t3_configured,
            "config_path": str(t3_path),
        },
        "cli": {
            "installed": _has_bin("flint", [Path.home() / ".local/bin/flint", Path("/opt/homebrew/bin/flint"), Path("/usr/local/bin/flint")]),
        },
    }
