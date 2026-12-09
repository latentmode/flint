"""Apply 31 half-strength BF16 donor edits to a verified Q4X-min checkpoint with Flint's quantizer."""
import argparse
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import struct
import subprocess
import sys
import tempfile

import mlx.core as mx
import numpy as np

HERE = Path(__file__).resolve().parent
BASE_REV = "f530f7ab735fe1be80f03941e972682e55a00af2"
DONOR_REV = "589cbbc5b9ca330aaed92a76742048c4614c4059"
STOCK_REV = "849378c8db0d4537b7c6731738147378729d8920"
FLINT_REV = "0058240effd7b29ae939bc6656917f7e3896e261"
FLINT_FILE_SHA = "bd9a68b8926377204c53c6a5ddbe0d67ce48d806641e0718819f42a39714df96"
IMATRIX_SHA = "03d3a14a4ba422c88d0c6b25350afe9afe7e1668e4a185930bd12233f0c7a6d8"
TRUNK = "trunk-min.safetensors"
PARTS = ("weight", "scales", "biases")


def require(test, reason):
    if not test:
        raise ValueError(reason)


def read_map(filename):
    records = json.loads((HERE / filename).read_bytes())
    require(len(records) == len({r["name"] for r in records}) == 31, "donor/stock list length")
    return {r["name"]: r for r in records}


def tensor(directory, info):
    source = (directory / (info["name"] + ".bf16")).read_bytes()
    require(len(source) == info["size"] and hashlib.sha256(source).hexdigest() == info["sha256"],
            f"Source bytes mismatch for {info['name']}")
    raw = np.frombuffer(source, dtype="<u2").reshape(info["shape"])
    return mx.array(raw).view(mx.bfloat16)


def blend(stock, donor):
    # Separating the arithmetic steps fixes the requested FP32 operation order.
    stock32 = stock.astype(mx.float32)
    difference = donor.astype(mx.float32) - stock32
    halfway = difference * mx.array(0.5, dtype=mx.float32)
    return (stock32 + halfway).astype(mx.bfloat16)


def packed(weight, importance, encoder, bits):
    w, s, b, err = encoder(weight, bits=bits, group_size=64, imatrix_diag=importance)
    require(w.dtype == mx.uint32 and s.dtype == b.dtype == mx.bfloat16, "Unexpected encoding dtype")
    blobs = [np.asarray(v).tobytes() for v in (w, s.view(mx.uint16), b.view(mx.uint16))]
    return list(zip(blobs, (tuple(w.shape), tuple(s.shape), tuple(b.shape)))), err


def clone(base, out, ordinary):
    allowed = [name for line in (HERE / "base-sha256.txt").read_text().splitlines()
               if (name := line.split("  ", 1)[1])]
    for name in allowed:
        src, dest = base / name, out / name
        dest.parent.mkdir(exist_ok=True, parents=True)
        if src.suffix == ".safetensors" and sys.platform == "darwin" and not ordinary:
            subprocess.run(["cp", "-c", str(src), str(dest)], check=True)
        else:
            shutil.copyfile(src, dest)
        if src.samefile(dest):
            raise RuntimeError(f"Checkpoint copy shares inode for {name}")
    (out / TRUNK).chmod(0o644)


def build(args, stage):
    quant_file = args.flint / "flint" / "tools" / "build_q4x.py"
    require(hashlib.sha256(quant_file.read_bytes()).hexdigest() == FLINT_FILE_SHA, "Flint quantizer mismatch")
    encoder = runpy.run_path(str(quant_file))["quantize_imatrix_clip"]
    calibration = HERE / "calibration-31.npz"
    require(hashlib.sha256(calibration.read_bytes()).hexdigest() == IMATRIX_SHA, "Calibration mismatch")
    records, stock = read_map("donor_tensors.json"), read_map("stock_tensors.json")
    require(set(records) == set(stock), "Stock/donor projection list differs")
    qcfg = json.loads((args.base / "config.json").read_bytes())["quantization"]
    index = json.loads((args.base / "model.safetensors.index.json").read_bytes())["weight_map"]
    clone(args.base, stage, args.copy)
    full_reference = json.loads((HERE / "full-strength-reference.json").read_bytes())
    result = []
    replaced = 0
    with np.load(calibration, allow_pickle=False) as imatrix, (stage / TRUNK).open("r+b") as out:
        size = struct.unpack("<Q", out.read(8))[0]
        header = json.loads(out.read(size))
        data_start = size + 8
        for name, record in records.items():
            module = name.replace("model.language_model.", "language_model.model.", 1).removesuffix(".weight")
            bits = qcfg[module]["bits"]
            require(qcfg[module]["group_size"] == 64 and qcfg[module]["mode"] == "affine"
                    and bits in (4, 5), f"Unexpected target spec for {module}")
            imp = mx.array(imatrix[module + ".in_sum2"])
            require(tuple(imp.shape) == (record["shape"][1],), "Wrong calibration shape")
            original_bf16 = tensor(args.stock_dir, stock[name])
            donor_bf16 = tensor(args.donor_dir, record)
            blended_bf16 = blend(original_bf16, donor_bf16)
            blend_bytes = np.asarray(blended_bf16.view(mx.uint16)).tobytes()
            blend_hash = hashlib.sha256(blend_bytes).hexdigest()
            require(blend_hash not in (stock[name]["sha256"], record["sha256"]), f"Degenerate blend at {name}")
            control, control_error = packed(original_bf16, imp, encoder, bits)
            full, _ = packed(donor_bf16, imp, encoder, bits)
            full_hashes = {part: hashlib.sha256(data).hexdigest() for part, (data, _) in zip(PARTS, full)}
            require(full_hashes == full_reference[module], f"Full-strength control did not reproduce {module}")
            modified, blend_error = packed(blended_bf16, imp, encoder, bits)
            component_info = {}
            for part, (original, original_shape), (new, new_shape) in zip(PARTS, control, modified):
                key = module + "." + part
                require(index[key] == TRUNK, f"Target moved out of trunk: {key}")
                entry = header[key]
                lo, hi = entry["data_offsets"]
                require(tuple(entry["shape"]) == original_shape == new_shape
                        and entry["dtype"] == ("U32" if part == "weight" else "BF16")
                        and len(new) == len(original) == hi - lo, f"Packing mismatch: {key}")
                out.seek(data_start + lo)
                require(out.read(hi - lo) == original, f"Stock BF16 did not reproduce target {key}")
                require(original != new, f"Blended replacement equals stock at {key}")
                require(hashlib.sha256(new).hexdigest() != full_hashes[part],
                        f"Blended component equals full-strength component at {key}")
                out.seek(data_start + lo)
                out.write(new)
                replaced += len(new)
                component_info[part] = dict(stock_sha256=hashlib.sha256(original).hexdigest(),
                                            edited_sha256=hashlib.sha256(new).hexdigest(), bytes=len(new))
            result.append(dict(module=module, source_name=name, bits=bits, group_size=64,
                               original_bf16_sha256=stock[name]["sha256"], donor_bf16_sha256=record["sha256"],
                               original_relative_weighted_rmse=control_error,
                               blended_bf16_sha256=blend_hash, full_strength_component_sha256=full_hashes,
                               blended_relative_weighted_rmse=blend_error, components=component_info))
            mx.clear_cache()
            print(f"{len(result)}/31 {module}", flush=True)
    require(replaced == 71_368_704, "Unexpected aggregate edit size")
    manifest = dict(base_model="latentmode/Qwen4-35B-A3B-Q4X-min", base_revision=BASE_REV,
                    donor="aimeri/Qwen4-35B-A3B-heretic", donor_revision=DONOR_REV,
                    original_bf16_revision=STOCK_REV, flint_revision=FLINT_REV, quantizer_sha256=FLINT_FILE_SHA,
                    calibration_sha256=IMATRIX_SHA, original_calibration_cache_sha256=
                    "997dac42e735591a210c12113a1c4f2234518ac93f45f5df85c0f528e797ddc0",
                    blend_strength=0.5, blend_formula="stock + 0.5 * (donor - stock)",
                    blend_compute_dtype="F32", blend_storage_dtype="BF16", blend_rounding="nearest ties to even",
                    edited_bytes=replaced, records=result)
    (stage / "edit_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("base", "donor-dir", "stock-dir", "flint", "out"):
        parser.add_argument("--" + arg, type=Path, required=True)
    parser.add_argument("--copy", action="store_true", help="Make regular copies across filesystems")
    args = parser.parse_args()
    dest = args.out.resolve()
    require(not dest.exists() and not dest.is_relative_to(args.base.resolve()), "Choose a new sibling destination")
    dest.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=dest.parent, prefix=".q4x-build-") as temp:
        stage = Path(temp) / "checkpoint"
        stage.mkdir()
        build(args, stage)
        require(not dest.exists(), "Destination appeared during the build")
        stage.rename(dest)
    print(f"Built {dest}")


if __name__ == "__main__":
    main()
