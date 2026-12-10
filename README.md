<p align="center">
  <img src="assets/flint-logo.png" alt="Flint" width="76" />
</p>

<h1 align="center">Flint</h1>

<p align="center">
  <strong>Run Qwen4-35B-A3B locally on your Mac at 160+ tok/s.</strong><br />
  A fast, Apple Silicon–only Metal 4 inference engine and macOS menu bar app — with vision, 1M-token context, speculative decoding, and 1-click setup for OpenCode, Pi &amp; T3 Code.
</p>

<p align="center">
  <a href="https://github.com/latentmode/flint/releases/latest">Download DMG</a> ·
  <a href="https://huggingface.co/latentmode">Models on Hugging Face</a> ·
  <a href="#benchmarks">Benchmarks</a>
</p>

<p align="center">
  <img src="assets/flint-app.png" alt="Flint macOS App" width="760" />
</p>

## Install

```bash
brew install --cask latentmode/tap/flint
```

Installs **`Flint.app`** into `/Applications` and adds **`flint`** to your `PATH` (Developer ID signed & Apple notarized). Prefer a direct download? Grab the latest `.dmg` from [GitHub Releases](https://github.com/latentmode/flint/releases/latest).

> **Requires:** Apple Silicon **M3, M4, M5, or M6** Mac running **macOS 26.4+** (Metal 4). M1 and M2 are not supported.

---

## Quick Start

1. **Open Flint** from Applications — it lives in your macOS menu bar with live `tok/s` telemetry and a quick model switcher.
2. **Download a model** in 1 click from the **Models** tab (or paste any Hugging Face URL / import a local folder or `.gguf` file).
3. **Connect your coding agent** in 1 click from the **Agents** tab (**OpenCode**, **Pi**, **T3 Code**, or any OpenAI-compatible client at `http://127.0.0.1:8000/v1`).

### Or use the CLI

```bash
flint catalog                                          # List LatentMode models on Hugging Face
flint download latentmode/Qwen4-35B-A3B-Q4X-min        # Fast hf-xet download
flint serve --model latentmode/Qwen4-35B-A3B-Q4X-min   # Start the Metal 4 server (add --language-only to disable vision)
flint setup all                                        # Wire up OpenCode, Pi & T3 Code configs automatically
flint setup t3code                                     # Configure T3 Code (~/.t3/userdata/settings.json)
flint opencode                                         # Launch OpenCode connected to Flint
```

---

## Models

Flint discovers every public `latentmode` checkpoint on Hugging Face automatically:

| Model | Size | Notes |
|---|---:|---|
| [`latentmode/Qwen4-35B-A3B-Q4X-min`](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min) | 34.4 GB | Flagship mixed-precision build (**95.73% HumanEval**, vision, 1M context) |
| [`latentmode/Qwen4-35B-A3B-Q4X-min-heretic`](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min-heretic) | 34.4 GB | Half-strength Heretic variant ([recipe & paired evals](flint/checkpoints/q4x-min-heretic/README.md)) |
| [`latentmode/Qwen4-35B-A3B-Q4X-min-heretic-heavy`](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min-heretic-heavy) | 34.4 GB | Full-strength Heretic variant ([build and benchmarks](https://github.com/latentmode/Qwen4-35B-A3B-Q4X-min-heretic-heavy)) |
| [`latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent`](https://huggingface.co/latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent) | 24.2 GB | Compact 3-bit checkpoint for tighter memory budgets |
| [`latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic`](https://huggingface.co/latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic) | 24.2 GB | Compact 3-bit Heretic variant |
| [`RadixArk/Qwen4-35B-A3B-Dflash2`](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2) | ~1.5 GB | DFlash2 speculative drafter (1-click toggle in Models) |

---

## Benchmarks

Measured on an **Apple M4 Pro** (20-core Apple9 GPU, 48 GB unified memory, `219.1 GB/s` DRAM, macOS 27.0) running [`latentmode/Qwen4-35B-A3B-Q4X-min`](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min) with DFlash2 speculative decoding:

| Benchmark | Upstream Splash 1.7.8 | **Flint** | Gain |
|---|---:|---:|---:|
| `code_greedy` (1024 tok, nominal) | 143.7–148.3 tok/s | **158.5–164.3 med** (peak **166.9**, **181.4** short CLI) | **+10–14%** |
| `prose_greedy` (1024 tok, nominal) | 89.8–91.3 tok/s | **99.5–106.9 med** (peak **110.3**) | **+11–17%** |
| `decode-profile` B1 `--plain 8` | ~24.2 ms (920 dispatches) | **21.74 ms (719 dispatches)** | **−201 dispatches, +11.3%** |
| 108K / 213K context prefill & decode | — | **724.8 / 699.9 prefill · 89.0 / 90.9 decode** | **100% needle recall** |

<details>
<summary><strong>Under the hood: Metal 4 optimizations over upstream Splash</strong></summary>

1. **Apple9 Hybrid `GgufMatrix` + `GgufStaged` + `GgufRegister` Dispatch (`M3/M4`):** Hardware-independent simdgroup-staged Metal 4 `matmul2d` path (`matrix_sums_stage`), routing narrow/tall projections (`n <= 512 && k >= 1024`) to `GgufMatrix`, small-K (`k <= 512`) to `GgufStaged`, and wide projections to `GgufRegister`. Unlocks fused `EpHyperLow`, eliminating **162 dispatches/step**.
2. **Fused `moe_combine` into `hyper_connection_combine_norm` (M3–M6):** Combines routed + shared expert outputs in a `4 KB` threadgroup buffer directly inside the next mix norm, eliminating **39 `moe_combine` dispatches/step** (bit-exact).
3. **3-Row Column GEMV Tile & Apple9 Pro MoE K-Partition Calibration:** Adds `gguf_column3_*` (`+9.5%` faster `3:8` decode steps) and calibrates MoE K-partitions for 14–24 core Apple9 GPUs (`KernelCalibration.hpp`).
4. **Qwen4 `98,304`-Token `DraftVocabulary` + Fused `draft_conv_table16` (M3–M6):** Cuts draft `lm_head` by **33.6%** (`−70 MB/cycle`) with lossless fallback to `248,000` on CJK/multilingual text, and fuses `draft_conv` with `Table16` packing (**−10 dispatches/cycle**).

All 7 Metal/engine test suites pass (`draft-vocabulary`, `draft-attention`, `draft-selector`, `qwen4-kernels`, `gguf-projection`, `gguf-moe`, and `decode-profile --warmups on --serving-check on` with 0 runtime pipelines created while serving).

</details>

---

## Build from Source

```bash
git clone https://github.com/latentmode/flint.git
cd flint
make -j10
./flint/bin/flint --help
```

- [`flint/app/`](flint/app/) & [`flint/webui/`](flint/webui/) — macOS menu bar app (`SwiftUI` + `WKWebView` HeroUI v3 desktop UI)
- [`flint/bin/flint`](flint/bin/flint) & [`flint/cli.py`](flint/cli.py) — Unified CLI (`serve`, `download`, `catalog`, `models`, `setup`, `opencode`, `pi`, `app`)
- [`flint/scripts/build_dmg.sh`](flint/scripts/build_dmg.sh) — Self-contained `Flint.app` + signed/notarized `.dmg` packager
- [`flint/tools/build_q4x.py`](flint/tools/build_q4x.py) — MLX imatrix clip-search builder for `Qwen4-35B-A3B-Q4X-min`
- [`flint/dflash_distill/`](flint/dflash_distill/) — On-policy DFlash2 MLX distillation pipeline

---

## License & Attribution

Flint is derived from **[Splash](https://github.com/incoai/splash)** and licensed under the **Apache License 2.0** (see [`LICENSE`](LICENSE), [`THIRD_PARTY_NOTICES`](THIRD_PARTY_NOTICES), and [`docs/UPSTREAM_SPLASH_README.md`](docs/UPSTREAM_SPLASH_README.md)). All modified source files carry Apache 2.0 §4(b) modification notices.
