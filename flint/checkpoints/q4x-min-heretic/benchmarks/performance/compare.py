"""Check that both arms completed the same requests; summarize paired runtime observations."""
import argparse
import json
from pathlib import Path
from statistics import median


def cases(path,short=False):
    records = [json.loads(line) for line in path.read_text().splitlines()]
    if records[0]["type"]!="run" or records[-1]["type"]!="end":
        raise ValueError("Incomplete arm")
    entries = records[1:-1]
    sequence = [("warmup",0),*(("code",i) for i in range(1,6)),*(("prose",i) for i in range(1,6))]
    if not short:
        sequence.extend([("ocr",1),("shapes",1),("retrieval",1)])
    if [(r["case"],r["rep"]) for r in entries] != sequence:
        raise ValueError("Unexpected benchmark workload")
    for r in entries:
        counters = r["requests_before"], r["requests_after"]
        if any(counters[1][k]-counters[0][k]!=1 for k in ("submitted","completed")):
            raise ValueError("Unexpected additional request")
        if r["usage"]["prompt_tokens_details"]["cached_tokens"] or (r["max_observed_active"] or 0)>1:
            raise ValueError("Expected cold, isolated requests")
    return records[0], entries


def summary(run, items):
    result = {"model":run["model"],"context_window":run["context_length"],"power":run["power"],
              "initial_metal_current_GiB":run["status"]["memory_actual"]["current_bytes"]/(1<<30)}
    for group in ("code","prose"):
        selected = [r for r in items if r["case"]==group]
        if not all(r["usage"]["completion_tokens"]==1024 for r in selected):
            raise ValueError(f"A {group} response ended before 1,024 tokens")
        rates = [r["timings"]["predicted_per_second"] for r in selected]
        spec = [r["metrics"]["speculation"] for r in selected]
        accepted = sum(s["accepted_draft_tokens"] for s in spec)
        drafted = sum(s["drafted_tokens"] for s in spec)
        cycles = sum(s["cycles"] for s in spec)
        result[group]={"request_count":len(selected),"decode_tps_median":median(rates),
                       "decode_tps_min":min(rates),"decode_tps_max":max(rates),
                       "draft_proposed_total":drafted,"draft_accepted_total":accepted,"draft_cycles_total":cycles,
                       "draft_acceptance_fraction":accepted/drafted,"yield_tokens_per_cycle":1+accepted/cycles,
                       "sampled_metal_peak_GiB":max(r["max_sampled_metal_bytes"] for r in selected)/(1<<30)}
    for r in items:
        if r["case"] in ("ocr","shapes"):
            result[r["case"]]={"answer":r["output"],"finish_reason":r["finish_reason"]}
        if r["case"]=="retrieval":
            result["retrieval"]={"exact":r["exact"],"answer":r["output"],"prompt_tokens":r["usage"]["prompt_tokens"],
                                 "cached_tokens":r["usage"]["prompt_tokens_details"]["cached_tokens"],
                                 "ttft_s":r["metrics"]["request_latency"]["ttft_ms"]/1000,
                                 "prefill_tps":r["timings"]["prompt_per_second"],
                                 "sampled_metal_peak_GiB":r["max_sampled_metal_bytes"]/(1<<30),
                                 "server_metal_peak_since_start_GiB":r["end_memory_actual"]["peak_bytes"]/(1<<30)}
    return result


def pair(baseline,candidate,short=False):
    a, first=cases(baseline,short)
    b, second=cases(candidate,short)
    return match(a,first,b,second)


def match(a,first,b,second):
    for x,y in zip(first,second,strict=True):
        keys=("case","rep","prompt_sha256","image_sha256","temperature","max_tokens","reasoning_effort")
        if any(x[k]!=y[k] for k in keys) or x["usage"]["prompt_tokens"]!=y["usage"]["prompt_tokens"]:
            raise ValueError("The request bodies differ")
    salts=[r["cache_salt"] for r in first+second]
    if len(set(salts))!=len(salts) or a["runner_sha256"]!=b["runner_sha256"]:
        raise ValueError("Unexpected runner change or duplicate salt")
    aid,bid=a["status"]["identity"],b["status"]["identity"]
    if aid["cache"]["build_id"]!=bid["cache"]["build_id"] or aid["kv"]["target_model_sha256"]==bid["kv"]["target_model_sha256"]:
        raise ValueError("Runtime identity check failed")
    original,variant=summary(a,first),summary(b,second)
    data={"baseline":original,"candidate":variant}
    data["relative_median_decode_change_pct"]={
        k:100*(variant[k]["decode_tps_median"]/original[k]["decode_tps_median"]-1) for k in ("code","prose")}
    return data


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("baseline",type=Path)
    ap.add_argument("candidate",type=Path)
    ap.add_argument("--short",action="store_true",help="compare only the optional warmup + ten-request repeat")
    ap.add_argument("--repeat",type=Path,nargs=2,metavar=("BASELINE_REPEAT","CANDIDATE_REPEAT"),
                    help="add a second short comparison and pooled earlier-control sensitivity medians")
    ap.add_argument("--post-control",type=Path,help="fresh short control collected after the second candidate arm")
    args=ap.parse_args()
    data=pair(args.baseline,args.candidate,args.short)
    if args.repeat:
        data["second_comparison"]=pair(*args.repeat,short=True)
        data["combined"]={}
        all_salts=[]
        for name,primary,repeat in zip(("baseline","candidate"),(args.baseline,args.candidate),args.repeat):
            run_a,rows_a=cases(primary)
            run_b,rows_b=cases(repeat,short=True)
            for x,y in zip(rows_a[:len(rows_b)],rows_b,strict=True):
                if (x["model"],x["prompt_sha256"],x["max_tokens"])!=(y["model"],y["prompt_sha256"],y["max_tokens"]):
                    raise ValueError("Primary and repeat requests used different inputs")
            if run_a["runner_sha256"]!=run_b["runner_sha256"] or run_a["status"]["identity"]["cache"]["build_id"]!=run_b["status"]["identity"]["cache"]["build_id"]:
                raise ValueError("Runtime or base runner differed across both runs")
            all_salts.extend(r["cache_salt"] for r in rows_a+rows_b)
            data["combined"][name]={k:v for k,v in summary(run_a,rows_a+rows_b).items() if k in ("model","code","prose")}
        if len(all_salts)!=len(set(all_salts)):
            raise ValueError("Salt reused across runs")
        combined=data["combined"]
        combined["relative_median_decode_change_pct"]={
            k:100*(combined["candidate"][k]["decode_tps_median"]/combined["baseline"][k]["decode_tps_median"]-1)
            for k in ("code","prose")}
        if args.post_control:
            pre,pre_cases=cases(args.repeat[0],short=True)
            post,post_cases=cases(args.post_control,short=True)
            cand_a,ca_cases=cases(args.candidate)
            cand_b,cb_cases=cases(args.repeat[1],short=True)
            ca_cases=ca_cases[:len(pre_cases)]
            if not pre["start"]<cand_a["start"]<cand_b["start"]<post["start"]:
                raise ValueError("Expected control, candidate, candidate, control chronological order")
            if pre["model"]!=post["model"] or cand_a["model"]!=cand_b["model"]:
                raise ValueError("Expected stable target IDs across repeated arms")
            new_salts=[r["cache_salt"] for r in post_cases]
            if len(set(all_salts+new_salts))!=len(all_salts)+len(new_salts):
                raise ValueError("A post-control request reused an earlier salt")
            data["bracketed_short"]={
                "control_then_candidate":match(pre,pre_cases,cand_a,ca_cases),
                "candidate_then_control":match(post,post_cases,cand_b,cb_cases),
                "combined":match(pre,pre_cases+post_cases,cand_a,ca_cases+cb_cases)}
    elif args.post_control:
        ap.error("--post-control requires --repeat")
    print(json.dumps(data,indent=2))


if __name__=="__main__":
    main()
