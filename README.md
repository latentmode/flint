# Flint

**Flint** is a single-model, Apple Silicon–specialized Metal 4 LLM inference engine and mixed-precision checkpoint build for **Qwen4-35B-A3B** (with vision, 1M-token SSD-backed context, and DFlash2 speculative decoding), forked from [Splash](https://github.com/incoai/splash) (Apache 2.0).

- **Model Checkpoint on Hugging Face:** [`latentmode/Qwen4-35B-A3B-Q4X-min`](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min) (`34.35 GB`, **95.73% HumanEval**, vision + 1M context)
- **Drafter:** [`RadixArk/Qwen4-35B-A3B-Dflash2`](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2)

---

## Hardware & OS Support

- **Supported:** Apple Silicon **M3, M4, M5, and M6** Macs (Base, Pro, Max, Ultra — Apple GPU families 9, 10, and 11) running **macOS 26.4+** (Metal 4).
- **Not supported:** M1 / M2 (Apple7 / Apple8) are out of scope.
- **Tested Hardware:** Apple M4 Pro (20-core Apple9 GPU, 48 GB unified memory, `219.1 GB/s` probed DRAM bandwidth, macOS 27.0).

---

## Key Optimizations Over Upstream Splash

1. **Apple9 Hybrid `GgufMatrix` + `GgufStaged` + `GgufRegister` Dispatch (`M3/M4`):**
   - Added a hardware-independent simdgroup-staged Metal 4 `matmul2d` path (`matrix_sums_stage`, `_m8/_m16/_m32/_m48/_m64`, aliased onto `Shared::parts[sg]` with zero extra threadgroup memory).
   - Routes narrow/tall projections (`n <= 512 && k >= 1024`, including all 81 HyperConnection `down` `256×8192` projections and `DFlashDraft` `512×2048`/`256×2048` projections) to `GgufMatrix`, small-K projections (`k <= 512`, all 81 HyperConnection `up` `8192×256`) to `GgufStaged` (`Plain`), and wide projections (`GDN qkvz`, `QSA qkv`, output projections, `lm_head`) to `GgufRegister` (`Table16`).
   - Unlocks fused `EpHyperLow` inside `gguf_matrix_l_m8`, eliminating **162 dispatches/step**.
2. **Fused `moe_combine` into `hyper_connection_combine_norm` (All M3/M4/M5/M6):**
   - `hyper_connection_moe_combine_norm_{quarters,loaded}_{2048,2560}` combines routed + shared expert outputs in a `4 KB` threadgroup buffer directly inside the next mix norm, eliminating **39 `moe_combine` dispatches/step** and the `h.branch` DRAM round-trip (**bit-exact**).
3. **3-Row Column GEMV Tile (`gguf_column3_*`) & Apple9 Pro MoE K-Partition Calibration:**
   - Adds a 3-row register GEMV tile (`+9.5%` faster `3:8` decode steps) and calibrates MoE K-partitions (`2/2` at `R=2, 3`; `2/1` at `R=4, 8, 16`) for 14–24 core Apple9 GPUs (`KernelCalibration.hpp`).
4. **Qwen4 `98,304`-Token `DraftVocabulary` + Fused `draft_conv_table16` (All M3/M4/M5/M6):**
   - Verified `0` pure-ASCII tokens in `[98304, 148288)` in Qwen4's `tiktoken.model`; shrinking the draft `lm_head` from `148,288` → `98,304` cuts **33.6%** (`-70 MB/cycle`) with automatic lossless fallback to `248,000` on CJK/multilingual text.
   - Fuses Prepare-stage `draft_conv` with `Table16` layout packing (`draft_conv_table16`), eliminating **10 `decode_linear_gguf_prepare` dispatches/cycle** (**−1.03 ms/cycle / +4.1%**).

---

## Benchmarks (20-core M4 Pro, [`latentmode/Qwen4-35B-A3B-Q4X-min`](https://huggingface.co/latentmode/Qwen4-35B-A3B-Q4X-min))

| Benchmark | Upstream Splash 1.7.8 | **Flint** | Gain |
|---|---:|---:|---:|
| `decode-profile` B1 `--plain 8` | ~24.2 ms (920 dispatches) | **21.74 ms (719 dispatches)** | **−201 dispatches, +11.3%** |
| 1-lane step costs (`3:8` / `8:8` / `9:16` / `16:16`, nominal) | 22.95 / 26.70 / 33.79 / 39.54 ms | **20.95 / 25.04–25.32 / 31.58–31.84 / 35.13–35.60 ms** | **+9.5% / +5.5–6.6% / +6.1–7.0% / +11.1–12.5%** |
| `code_greedy` (1024 tok, nominal thermal) | 143.7–148.3 tok/s med | **158.5–164.3 med** (peak **166.9**; **181.4** short CLI) | **+10% to +14%** |
| `prose_greedy` (1024 tok, nominal thermal) | 89.8–91.3 tok/s med | **99.5–106.9 med** (peak **110.3**) | **+11% to +17%** |
| 108K / 213K context prefill & decode | — | **724.8 / 699.9 prefill, 89.0 / 90.9 decode** | 100% needle recall |

> **Verification:** All 7 Metal/engine test suites pass (`draft-vocabulary`, `draft-attention`, `draft-selector`, `qwen4-kernels`, `gguf-projection`, `gguf-moe`, and `decode-profile --warmups on --serving-check on` with **0 runtime pipelines** created while serving).

### Measured & Rejected Experiments
- **4-bit `lm_head` (`af4g64` vs `af5g64`):** Only saved `~0.27 ms/cycle` (`~1.0%`) while doubling `lm_head` error and dropping DFlash2 acceptance `2.55 → 2.25 tok/cycle` (`-11.8%`, ~10% slower net). Kept `af5g64`.
- **Single-TG fused MoE `select + group`:** Passed `gguf-moe` bit-for-bit, but lost fixed-row ABBA by `+0.37 ms/cycle` (1 GPU core running 8 rows sequentially vs 8 cores running `select` in parallel + 1 TG `group`). Reverted.
- **General-domain DFlash2 fine-tune:** On 211 general sequences, `Q4X-min`'s 95.9% BF16 alignment left no general-domain gap over `RadixArk`; the MLX distillation pipeline is preserved in [`flint/dflash_distill/`](flint/dflash_distill/) for private domain-specific corpora.

---

## Quickstart

### Option A — Homebrew (Recommended — installs `Flint.app` + `flint` CLI)
```bash
brew install --cask latentmode/tap/flint
```
*(Installs **`Flint.app`** into `/Applications` and links **`flint`** onto your `PATH`. Because the app is currently ad-hoc signed, if macOS Gatekeeper prompts on first launch, run `xattr -dr com.apple.quarantine /Applications/Flint.app` once.)*

### Option B — Direct `.dmg` Download
1. Download **`Flint-0.2.0-arm64.dmg`** from [GitHub Releases](https://github.com/latentmode/flint/releases/latest).
2. Drag **`Flint.app`** to `/Applications` (on first open, if macOS Gatekeeper prompts, run `xattr -dr com.apple.quarantine /Applications/Flint.app` once).
3. Launch **Flint** — it lives quietly in your **macOS menu bar** with:
   - **Fast in-UI model downloads** (multi-connection `hf-xet` with live GB & MB/s progress) for `Qwen4-35B-A3B-Q4X-min`, `oQ3e-coherent`, `oQ3e-heretic`, `DFlash2`, or any custom Hugging Face `owner/repo`
   - **1-click Start / Stop**, Vision toggle, DFlash2 toggle, port & memory cap
   - **1-click OpenCode, Pi, and `flint` CLI setup**

### Option C — CLI Workflow (OpenCode, Pi, Claude Code, Codex)
```bash
# 1. Fast hf-xet download (or skip — `flint serve` auto-downloads on first run)
flint download latentmode/Qwen4-35B-A3B-Q4X-min

# 2. Serve with vision + 1M context + DFlash2 speculative decoding
flint serve \
  --model latentmode/Qwen4-35B-A3B-Q4X-min \
  --draft-model RadixArk/Qwen4-35B-A3B-Dflash2 \
  --max-memory 35G
# Add --language-only to disable vision and save RAM.

# 3. Connect OpenCode or Pi (in a second terminal)
flint setup all      # Adds Flint provider + models to OpenCode & Pi configs (with automatic backups)
flint opencode       # Or launch OpenCode directly connected to the running Flint server
flint pi             # Or launch Pi directly connected to the running Flint server
```

### Option D — Build from Source (macOS 26.4+, Xcode Command Line Tools)
```bash
git clone https://github.com/latentmode/flint.git
cd flint
make -j10
./flint/bin/flint --help
```

---

## Repository Extras (`flint/`)

- [`flint/app/`](flint/app/) — Native SwiftUI macOS menu bar app (`Flint.app`) with in-UI `hf-xet` downloads and 1-click OpenCode/Pi/CLI setup.
- [`flint/bin/flint`](flint/bin/flint) & [`flint/cli.py`](flint/cli.py) — Unified `flint` CLI (`serve`, `download`, `models`, `setup`, `opencode`, `pi`, `claude`, `codex`, `app`).
- [`flint/scripts/build_dmg.sh`](flint/scripts/build_dmg.sh) — Self-contained `Flint.app` + compressed `.dmg` packager.
- [`flint/tools/build_q4x.py`](flint/tools/build_q4x.py) — Standalone MLX imatrix clip-search builder for `Qwen4-35B-A3B-Q4X-min`.
- [`flint/dflash_distill/`](flint/dflash_distill/) — Reusable on-policy DFlash2 MLX distillation pipeline (`collect_onpolicy.py`, `extract_hidden.py`, `train_dflash2.py`, `train_dflash2_lora.py`).

---

## Attribution & License

Flint is derived from **[Splash](https://github.com/incoai/splash)** and licensed under the **Apache License 2.0** (see [`LICENSE`](LICENSE), [`THIRD_PARTY_NOTICES`](THIRD_PARTY_NOTICES), and the preserved upstream [`docs/UPSTREAM_SPLASH_README.md`](docs/UPSTREAM_SPLASH_README.md)). All modified source files carry Apache 2.0 §4(b) modification notices.
