# Rebuild Qwen4-35B-A3B-Q4X-min-heretic

The nine output weight files total 34,351,579,745 bytes. The build uses the published Q4X-min base and two sets of 31 BF16 tensors. Each set downloads 241,172,480 bytes by HTTP range. All model repositories and the quantizer source below are public.

## Prepare the inputs

Use a Python 3.11 virtual environment on an Apple Silicon Mac. The original build used Python 3.11.10, MLX 0.32.5, NumPy 2.3.5 and psutil 7.2.2. Run these commands in an empty work directory. Set `REPRO` to the absolute path of this directory of scripts and manifests in your downloaded release.

```sh
REPRO=/absolute/path/to/release/repro
python3.11 -m venv .venv
. .venv/bin/activate
python -m pip install "mlx==0.32.5" "numpy==2.3.5" "psutil==7.2.2" huggingface_hub

hf download latentmode/Qwen4-35B-A3B-Q4X-min \
  --revision f530f7ab735fe1be80f03941e972682e55a00af2 --local-dir base
(cd base && shasum -a 256 -c "$REPRO/base-sha256.txt")

git clone https://github.com/latentmode/flint.git
git -C flint checkout --detach 0058240effd7b29ae939bc6656917f7e3896e261
python "$REPRO/fetch_edits.py" --source stock --out stock
python "$REPRO/fetch_edits.py" --source donor --out donor
```

The stock tensors come from [Qwen's BF16 checkpoint](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920). The edited tensors come from [aimeri's Heretic checkpoint](https://huggingface.co/aimeri/Qwen4-35B-A3B-heretic/tree/589cbbc5b9ca330aaed92a76742048c4614c4059). The two JSON input manifests specify the source shard, inclusive byte range, shape and SHA-256 for each tensor.

## Build and check the checkpoint

Choose a new destination. The default uses APFS copy-on-write clones with independent inodes. Put the base and output on the same APFS volume, or add `--copy` to allocate a full checkpoint copy on another filesystem. Budget about 35 GB for the base download and another 35 GB if making a full copy.

```sh
python "$REPRO/build_variant.py" --base base --stock-dir stock --donor-dir donor \
  --flint flint --out Qwen4-35B-A3B-Q4X-min-heretic

python "$REPRO/verify_variant.py" base Qwen4-35B-A3B-Q4X-min-heretic > verification.json
(cd Qwen4-35B-A3B-Q4X-min-heretic && shasum -a 256 -c "$REPRO/weights-sha256.txt")
```

Flint encodes both the stock and donor BF16 matrices using each target's original bit width, group size 64, U32 packed weights and BF16 scales and biases. The stock run must match all 93 existing component ranges exactly before the new directory becomes visible. Twenty projections use 5 bits and eleven use 4 bits. All edits land in the same trunk shard. The remaining eight shards retain their published hashes.

The importance vectors in `calibration-31.npz` are the 31 original float32 input second-moment vectors (`.in_sum2`) used by these projections. They contain 58,880 scalar values. They were extracted from the base build's `qwen4-35b-oqe-s128-l512.npz` cache, whose SHA-256 is `997dac42e735591a210c12113a1c4f2234518ac93f45f5df85c0f528e797ddc0`. The smaller archive has SHA-256 `03d3a14a4ba422c88d0c6b25350afe9afe7e1668e4a185930bd12233f0c7a6d8`. The builder calls the pinned Flint implementation of `quantize_imatrix_clip` and verifies its source digest.

The verifier compares all checkpoint headers, every payload byte outside the edit ranges, and all 19 inherited sidecars including the index, config, tokenizer and license. It validates the stock and donor SHA-256 of each changed range and checks for shared inodes. Published output digests are in `weights-sha256.txt`. `verification.json` records the original release's comparison. `edit_manifest.json` at the checkpoint root includes per-projection source, packed component digests and imatrix-weighted reconstruction errors.

Use the Flint runtime for this Q4X layout. The bit assignments used by the builder are under the base config's `quantization` key. The base also carries an older `quantization_config` section and an earlier calibration report. Both are preserved byte-for-byte.
