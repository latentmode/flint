"""Extract public power/thermal evidence for the time window covered by one Flint run."""
import argparse
from datetime import datetime
import json
from pathlib import Path
import re


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("requests",type=Path)
    ap.add_argument("server_log",type=Path)
    args=ap.parse_args()
    rows=[json.loads(row) for row in args.requests.read_text().splitlines()]
    if rows[0]["type"]!="run" or rows[-1]["type"]!="end":
        raise ValueError("Need one completed run")
    start=datetime.fromisoformat(rows[0]["start"]).astimezone()
    end=datetime.fromisoformat(rows[-1]["time"]).astimezone()
    if start.date()!=end.date():
        raise ValueError("Server log timestamps are time-of-day only. Provide manual review for a run crossing midnight.")
    changes=[]
    earlier=None
    for line in args.server_log.read_text(errors="replace").splitlines():
        m=re.match(r"^(\d\d:\d\d:\d\d) Thermal state: (\w+)(?: → (\w+))?$",line.strip())
        if not m:
            continue
        stamp=datetime.combine(start.date(),datetime.strptime(m[1],"%H:%M:%S").time(),start.tzinfo)
        if stamp < start.replace(microsecond=0):
            earlier=m[3] or m[2]
        elif stamp<=end and m[3]:
            changes.append({"local_time":stamp.isoformat(),"from":m[2],"to":m[3]})
    start_state=earlier or (changes[0]["from"] if changes else None)
    end_state=changes[-1]["to"] if changes else start_state
    observed=list(dict.fromkeys(row["power"] for row in rows if "power" in row))
    print(json.dumps({"model":rows[0]["model"],"power_sources":observed,"start":start.isoformat(),
                      "end":end.isoformat(),"start_thermal":start_state,"end_thermal":end_state,
                      "logged_thermal_transitions":changes},indent=2))


if __name__=="__main__":
    main()
