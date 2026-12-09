"""Export only checkpoint digests and release identities from a prepared local Flint assembly."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
from urllib import request
import os
import subprocess


def file_digest(path):
    digest = sha256()
    with path.open("rb") as source:
        while chunk := source.read(4 << 20):
            digest.update(chunk)
    return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:18174")
    parser.add_argument("--model", required=True)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--assembly", required=True, type=Path)
    parser.add_argument("--engine-dir", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    headers = {}
    if key := os.environ.get("FLINT_API_KEY"):
        headers["Authorization"] = "Bearer " + key
    def get(route):
        with request.urlopen(request.Request(args.url+route,headers=headers),timeout=8) as response:
            return json.load(response)
    url_model = get("/v1/models")["data"][0]
    if url_model["id"] != args.model:
        raise ValueError("Wrong server model identity")
    status = get("/status")
    manifest = json.loads(args.assembly.read_bytes())
    if Path(manifest["model"]).resolve()!=args.source.resolve():
        raise ValueError("Source path selected by the assembly differs from the requested checkpoint")
    weights = {key:{"bytes":value["bytes"],"digest":value["digest"]} for key,value in manifest["files"].items()
               if key.endswith(".safetensors")}
    trunk = args.source/"trunk-min.safetensors"
    if file_digest(trunk) != weights["target/trunk-min.safetensors"]["digest"]:
        raise ValueError("The selected trunk bytes differ from the prepared model")
    record = {"model":args.model,"ready":status["ready"],"assembly_id":args.assembly.parent.name,
              "source_name":args.source.name,"family":manifest["family"],"vision_format":manifest["vision_format"],
              "target_format":manifest["target_format"],"server_identity":status["identity"],
              "context_tokens":status["maximum_context_tokens"],"weights":weights,"independent_trunk_sha256_verified":True,
              "compiled_assets_sha256":{n:file_digest(args.engine_dir/n) for n in ("splash","splash.metallib","host-step.metallib")},
              "macos":subprocess.check_output(["sw_vers","-productVersion"],text=True).strip(),
              "hardware":subprocess.check_output(["sysctl","-n","machdep.cpu.brand_string"],text=True).strip(),
              "unified_memory_bytes":int(subprocess.check_output(["sysctl","-n","hw.memsize"],text=True)),
              "execution":{"max_memory":"35G","weights":"original","vision":True,"reasoning_effort":"none","per_request_cache_salts":True}}
    args.out.write_text(json.dumps(record,indent=2)+"\n")


if __name__=="__main__":
    main()
