"""Compare all model bytes with the published Q4X-min base and verify both sides of the 31 edits."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import struct

import numpy as np


CHUNK = 8 * 1024 * 1024
PARTS = ("weight", "scales", "biases")
PREFIX = "language_model.model.layers."
TRUNK = "trunk-min.safetensors"
HERE = Path(__file__).resolve().parent


def require(condition, message):
    if not condition:
        raise ValueError(message)


def expected_modules():
    modules = {f"{PREFIX}{i}.mlp.shared_expert.down_proj": 5 for i in range(20, 39)}
    for i in (20, 22, 24, 25, 29, 30, 33, 36, 37, 38):
        modules[f"{PREFIX}{i}.linear_attn.out_proj"] = 4
    modules[f"{PREFIX}23.self_attn.o_proj"] = 4
    modules[f"{PREFIX}31.self_attn.o_proj"] = 5
    return modules


def read_header(stream):
    size_bytes = stream.read(8)
    size = struct.unpack("<Q", size_bytes)[0]
    require(0 < size <= 100_000_000, f"Invalid header size in {stream.name}")
    raw = stream.read(size)
    require(len(raw) == size, f"Truncated header in {stream.name}")
    header = json.loads(raw)
    header.pop("__metadata__", None)
    return size_bytes + raw, header


def group(name):
    if name.startswith("mtp."):
        return "MTP"
    if name.startswith("vision_tower."):
        return "vision"
    if ".switch_mlp." in name:
        return "routed_experts"
    if ".ple." in name:
        return "PLE"
    return "other"


def verify_shard(source, variant, members, edits, counts):
    with source.open("rb") as base, variant.open("rb") as new:
        first, header = read_header(base)
        second, _ = read_header(new)
        require(first == second, f"Header bytes differ in {source.name}")
        require(set(header) == members, f"Header/index disagreement in {source.name}")
        old_hash, new_hash = hashlib.sha256(first), hashlib.sha256(second)
        cursor = 0
        touched = 0
        for name, entry in sorted(header.items(), key=lambda item: item[1]["data_offsets"][0]):
            start, end = entry["data_offsets"]
            require(start == cursor and end >= start, f"Invalid offsets for {name}")
            target = name in edits
            if target:
                shas = [hashlib.sha256(), hashlib.sha256()]
            left = end - start
            while left:
                size = min(left, CHUNK)
                a, b = base.read(size), new.read(size)
                require(len(a) == len(b) == size, f"Truncated tensor {name}")
                old_hash.update(a)
                new_hash.update(b)
                if target:
                    shas[0].update(a)
                    shas[1].update(b)
                else:
                    require(a == b, f"Unexpected change in {name}")
                left -= size
            if target:
                a, b = [h.hexdigest() for h in shas]
                require(a != b and edits[name] == {"stock_sha256": a, "edited_sha256": b, "bytes": end - start},
                        f"Edited component receipt mismatch at {name}")
                require(source.name == TRUNK, f"Edited tensor outside trunk at {name}")
                counts["edited"] += 1
                touched += end - start
            else:
                counts[group(name)] += 1
            cursor = end
        require(base.read(1) == new.read(1) == b"", f"Unexpected trailing bytes in {source.name}")
    return {"original_sha256": old_hash.hexdigest(), "variant_sha256": new_hash.hexdigest(),
            "bytes": len(first) + cursor, "tensor_count": len(header), "edited_ranges_bytes": touched}


def bf16_input(directory, entry):
    path = directory / (entry["name"] + ".bf16")
    data = path.read_bytes()
    require(hashlib.sha256(data).hexdigest() == entry["sha256"] and len(data) == entry["size"],
            f"Input BF16 digest or size mismatch at {entry['name']}")
    return np.frombuffer(data, dtype="<u2").reshape(entry["shape"])


def recompute_blends(stock_dir, donor_dir, records, full_reference):
    source_records = {
        kind: {e["name"]: e for e in json.loads((HERE / f"{kind}_tensors.json").read_bytes())}
        for kind in ("stock", "donor")
    }
    require(set(source_records["stock"]) == set(source_records["donor"]) ==
            {r["source_name"] for r in records.values()}, "Blend source names differ")
    total = Counter()
    for module, record in records.items():
        name = record["source_name"]
        require(name.replace("model.language_model.", "language_model.model.", 1).removesuffix(".weight")
                == module, f"Unrelated source and target: {name}")
        a, b = (bf16_input(folder, source_records[kind][name])
                for kind, folder in (("stock", stock_dir), ("donor", donor_dir)))
        require(a.shape == b.shape, f"Blend source shapes differ at {name}")
        require(record["original_bf16_sha256"] == source_records["stock"][name]["sha256"] and
                record["donor_bf16_sha256"] == source_records["donor"][name]["sha256"],
                f"Source receipt mismatch at {name}")
        # Independent CPU implementation. Operations materialize as separate FP32 arrays.
        af = np.left_shift(a.astype("<u4"), 16).view("<f4")
        bf = np.left_shift(b.astype("<u4"), 16).view("<f4")
        delta = np.subtract(bf, af, dtype=np.float32)
        midpoint = np.add(af, np.multiply(np.float32(0.5), delta, dtype=np.float32), dtype=np.float32)
        require(np.isfinite(midpoint).all(), f"Non-finite blend at {name}")
        raw = midpoint.view("<u4")
        # Bias plus retained least-significant bit implements BF16 round to nearest, ties to even.
        round_bias = np.uint32(0x7FFF) + ((raw >> 16) & 1)
        blended = ((raw + round_bias) >> 16).astype("<u2")
        require(hashlib.sha256(blended.tobytes()).hexdigest() == record["blended_bf16_sha256"],
                f"Independent BF16 midpoint digest mismatch at {name}")
        require(record["full_strength_component_sha256"] == full_reference[module], f"Full control mismatch: {name}")
        for part, c in record["components"].items():
            require(c["edited_sha256"] not in (c["stock_sha256"], full_reference[module][part]),
                    f"Half-strength component matches an endpoint: {module}.{part}")
        total["elements"] += a.size
        total["stock_donor_different_elements"] += int(np.count_nonzero(a != b))
        total["blend_stock_different_elements"] += int(np.count_nonzero(blended != a))
        total["blend_donor_different_elements"] += int(np.count_nonzero(blended != b))
    return dict(total)


def verify_full_reference(directory, records, reference):
    with (directory / TRUNK).open("rb") as file:
        first, header = read_header(file)
        for module in records:
            for part in PARTS:
                name = f"{module}.{part}"
                begin, end = header[name]["data_offsets"]
                file.seek(len(first) + begin)
                digest = hashlib.sha256(file.read(end - begin)).hexdigest()
                require(digest == reference[module][part], f"Reference checkpoint digest mismatch at {name}")
    return 3 * len(records)


def verify(base, variant, stock_dir, donor_dir, full_strength=None):
    expected = {line.split("  ", 1)[1]: line.split("  ", 1)[0] for line in
                (HERE / "base-sha256.txt").read_text().splitlines()}
    index_file = "model.safetensors.index.json"
    index = json.loads((base / index_file).read_bytes())["weight_map"]
    shards = sorted(set(index.values()))
    require(len(index) == 3260 and len(shards) == 9, "Unexpected size of Q4X-min checkpoint index")
    for p in (base, variant):
        require({s.name for s in p.glob("*.safetensors")} == set(shards), "Missing or extra shards")
    for path, digest in expected.items():
        a, b = base / path, variant / path
        require(not a.samefile(b), f"Source and variant share an inode at {path}")
        if path not in shards:
            blob = a.read_bytes()
            require(hashlib.sha256(blob).hexdigest() == digest and blob == b.read_bytes(),
                    f"Sidecar or published-base digest differs at {path}")
    config = json.loads((variant / "config.json").read_bytes())
    manifest = json.loads((variant / "edit_manifest.json").read_bytes())
    modules = expected_modules()
    records = {r["module"]: r for r in manifest["records"]}
    require(len(manifest["records"]) == len(records) == 31 and set(records) == set(modules), "Wrong edits")
    require(manifest["blend_strength"] == 0.5 and manifest["blend_compute_dtype"] == "F32" and
            manifest["blend_storage_dtype"] == "BF16" and manifest["blend_rounding"] == "nearest ties to even" and
            manifest["blend_formula"] == "stock + 0.5 * (donor - stock)", "Unexpected interpolation metadata")
    ref = json.loads((HERE / "full-strength-reference.json").read_bytes())
    require(set(ref) == set(modules), "Full-strength control coverage mismatch")
    blend_proof = recompute_blends(stock_dir, donor_dir, records, ref)
    if full_strength is not None:
        require(all(not (full_strength / s).samefile(variant / s) for s in shards), "Full-strength inode shared")
        blend_proof["full_strength_checkpoint_ranges_checked"] = verify_full_reference(full_strength, records, ref)
    edits = {}
    for name, bits in modules.items():
        require(config["quantization"][name] == {"bits": bits, "group_size": 64, "mode": "affine"},
                f"Unexpected packed format at {name}")
        r = records[name]
        require(r["bits"] == bits and r["group_size"] == 64 and set(r["components"]) == set(PARTS),
                f"Unexpected manifest format at {name}")
        for part in PARTS:
            key = name + "." + part
            require(index[key] == TRUNK, f"Unexpected shard for {key}")
            edits[key] = r["components"][part]
    counts = Counter()
    summaries = {}
    for shard in shards:
        members = {key for key, value in index.items() if value == shard}
        s = verify_shard(base / shard, variant / shard, members, edits, counts)
        require(s["original_sha256"] == expected[shard], f"Base differs from the published shard {shard}")
        require((s["variant_sha256"] != expected[shard]) == (shard == TRUNK), f"Unexpected shard diff at {shard}")
        summaries[shard] = s
    require(sum(counts.values()) == 3260 and counts.pop("edited") == 93, "Tensor count mismatch")
    require(counts["MTP"] == 76 and counts["vision"] == 333 and counts["routed_experts"] == 360
            and counts["PLE"] > 0, "Protected subsystem missing")
    changed_ranges_bytes = summaries[TRUNK]["edited_ranges_bytes"]
    require(changed_ranges_bytes == manifest["edited_bytes"] == 71_368_704, "Edited range size mismatch")
    return {"passed": True, "base": manifest["base_model"], "base_revision": manifest["base_revision"],
            "independent_inodes": len(expected), "identical_sidecars": len(expected) - len(shards),
            "blend_strength": 0.5, "independent_bf16_blend_hashes_verified": len(modules),
            "component_hashes_distinct_from_full_strength": len(edits), "blend_proof": blend_proof,
            "tensor_count": len(index), "edited_projections": 31, "edited_tensor_components": len(edits),
            "identical_tensor_components": sum(counts.values()), "identical_tensor_counts": dict(counts),
            "edited_ranges_bytes": changed_ranges_bytes, "whole_shards_identical": 8, "shards": summaries}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base", type=Path)
    parser.add_argument("variant", type=Path)
    parser.add_argument("--stock-dir", type=Path, required=True)
    parser.add_argument("--donor-dir", type=Path, required=True)
    parser.add_argument("--full-strength-dir", type=Path, help="Also compare the previous full-strength trunk ranges")
    args = parser.parse_args()
    print(json.dumps(verify(args.base, args.variant, args.stock_dir, args.donor_dir, args.full_strength_dir), indent=2))
