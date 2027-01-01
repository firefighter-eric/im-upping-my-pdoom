#!/usr/bin/env python3
"""Compare matching frame IDs, cut IDs and history resets in two timing traces."""
from pathlib import Path
import argparse
import csv
import json
import math
import statistics
import timings


def compare(slow, fast, target, prefix=None):
    if prefix is not None and prefix < 1:
        raise ValueError("Expected positive prefix length")
    def load(p):
        info = timings.measure(p, target, 0)
        with p.open(newline="") as src:
            rows = list(csv.DictReader(src))
        if prefix is not None and len(rows) < prefix:
            raise ValueError("Prefix exceeds measured frames")
        rows = rows[:prefix]
        pairs = [(int(q["frame"]), int(q["cut"]), int(q["reset"])) for q in rows]
        def measure(k):
            vals = sorted(float(q[k]) for q in rows)
            return dict(mean_ms=round(statistics.fmean(vals), 4),
                        p95_ms=round(vals[math.ceil(.95*len(vals))-1], 4),
                        sum_seconds=round(math.fsum(vals)/1000, 6))
        return pairs, dict(full_csv_sha256=info["source_sha256"],
                           gpu=measure("gpu_ms"), wall=measure("wall_ms"))
    a, x = load(slow)
    b, y = load(fast)
    if a != b:
        raise ValueError("Expected identical ordered (frame, cut, reset) tuples in both logs")
    ratios = {k: round(x[k]["mean_ms"]/y[k]["mean_ms"], 3) for k in ("gpu","wall")}
    return dict(frames=len(a), first=a[0][0], last=a[-1][0],
                history_resets=sum(q[2] for q in a), target_fps=target,
                speedup=ratios, slow=x, fast=y,
                scope="Matched timing rows including resets. Check resolution, camera, source hashes and timing boundaries separately. Excludes mux, verification and any pipe work outside wall_ms.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--slow", type=Path, required=True)
    parser.add_argument("--fast", type=Path, required=True)
    parser.add_argument("--target", type=float, required=True)
    parser.add_argument("--prefix", type=int, help="compare exactly this many rows from the start of both logs")
    args = parser.parse_args()
    try:
        print(json.dumps(compare(args.slow,args.fast,args.target,args.prefix),indent=2,allow_nan=False))
    except (OSError, KeyError, ValueError) as error:
        parser.error(str(error))
