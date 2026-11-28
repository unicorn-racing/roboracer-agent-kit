#!/usr/bin/env python3
"""results.jsonl -> a markdown table (median of repeats per case and RMW)."""
import json, statistics, sys
from collections import defaultdict
rows = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
groups = defaultdict(list)
for r in rows:
    groups[(r["case"], r["rmw"], r["qos"])].append(r)
cols = [("connected", "links"), "discovery_all_ms", "lat_p50_us", "lat_p99_worst_us", "loss_pct", "cpu_cores", "rss_mb"]
print("| case | RMW | QoS | runs | connected | discovery all (ms) | latency p50 (µs) | p99 worst topic (µs) | loss % | CPU (cores) | memory (MB) |")
print("|---|---|---|---|---|---|---|---|---|---|---|")
order = {"small": 0, "medium": 1, "large": 2, "xlarge": 3, "bigmsg": 4}
for (case, rmw, qos), rs in sorted(groups.items(), key=lambda kv: (order.get(kv[0][0], 9), kv[0][1], kv[0][2])):
    med = lambda k: statistics.median(r[k] for r in rs)
    conn = f"{int(med('connected'))}/{rs[0]['links']}"
    print(f"| {case} ({rs[0]['nodes']} nodes) | {rmw} | {qos} | {len(rs)} | {conn} | {med('discovery_all_ms'):.0f} | "
          f"{med('lat_p50_us'):.0f} | {med('lat_p99_worst_us'):.0f} | {med('loss_pct'):.2f} | {med('cpu_cores'):.2f} | {med('rss_mb'):.0f} |")
