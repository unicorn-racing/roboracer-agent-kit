#!/usr/bin/env python3
"""Runs one benchmark case: starts every node of the case as its own process (like a real stack), waits, and appends
one summary line to /out/results.jsonl. The RMW comes from the environment (run.sh sets it per run).

Cases (all at 50 Hz unless noted; each topic has `fanout` subscribers on other nodes):
  small   10 nodes x 2 topics, fanout 2, 256 B          ~2 000 deliveries/s
  medium  30 nodes x 4 topics, fanout 3, 256 B          ~18 000 deliveries/s
  large   60 nodes x 5 topics, fanout 3, 256 B          ~45 000 deliveries/s
  xlarge 100 nodes x 5 topics, fanout 3, 256 B          ~75 000 deliveries/s
  bigmsg   1 publisher: 1 MB at 10 Hz (point cloud) + 9 KB at 40 Hz (2D scan), 3 subscribers
"""
import argparse
import json
import os
import statistics
import subprocess
import time

BIN = os.environ.get("DDS_BENCH_BIN", "/ws/install/dds_bench/lib/dds_bench/dds_bench")

CASES = {
    "small": dict(nodes=10, topics=2, fanout=2, hz=50, size=256),
    "medium": dict(nodes=30, topics=4, fanout=3, hz=50, size=256),
    "large": dict(nodes=60, topics=5, fanout=3, hz=50, size=256),
    "xlarge": dict(nodes=100, topics=5, fanout=3, hz=50, size=256),
}


def graph(case):
    """Returns {node: (pubs [(topic, hz, size)], subs [topic])}."""
    if case == "bigmsg":
        g = {"lidar": ([("/cloud", 10, 1_000_000), ("/scan", 40, 9_000)], [])}
        for k in range(3):
            g[f"user{k}"] = ([], ["/cloud", "/scan"])
        return g
    c = CASES[case]
    g = {f"n{i}": ([], []) for i in range(c["nodes"])}
    for i in range(c["nodes"]):
        for k in range(c["topics"]):
            t = f"/t{i}_{k}"
            g[f"n{i}"][0].append((t, c["hz"], c["size"]))
            for f in range(1, c["fanout"] + 1):
                g[f"n{(i + f) % c['nodes']}"][1].append(t)
    return g


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--case", required=True)
    ap.add_argument("--rmw", required=True, help="label for the table")
    ap.add_argument("--duration", type=float, default=20)
    ap.add_argument("--warmup", type=float, default=2)
    ap.add_argument("--best-effort", action="store_true")
    ap.add_argument("--out", default="/out")
    a = ap.parse_args()

    g = graph(a.case)
    run_dir = f"/tmp/run_{a.case}"
    os.makedirs(run_dir, exist_ok=True)
    t0 = time.monotonic_ns()
    procs = []
    for name, (pubs, subs) in g.items():
        cmd = [BIN, "--name", name, "--duration", str(a.duration), "--warmup", str(a.warmup),
               "--t0", str(t0), "--out", f"{run_dir}/{name}.json"]
        for t, hz, size in pubs:
            cmd += ["--pub", f"{t}:{hz}:{size}"]
        for t in subs:
            cmd += ["--sub", t]
        if a.best_effort:
            cmd.append("--best-effort")
        procs.append(subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
    spawn_ms = (time.monotonic_ns() - t0) / 1e6
    for p in procs:
        try:
            p.wait(timeout=a.duration + 60)
        except subprocess.TimeoutExpired:
            p.kill()

    rows, cpu, rss, walls = [], 0.0, 0, []
    planned = sum(hz * len([1 for (_, s) in g.values() if t in s]) for (pubs, _) in g.values() for (t, hz, _) in pubs)
    missing_files = 0
    for name in g:
        try:
            d = json.load(open(f"{run_dir}/{name}.json"))
        except (OSError, ValueError):
            missing_files += 1
            continue
        cpu += d["cpu_s"]
        rss += d["maxrss_kb"]
        walls.append(d["wall_s"])
        rows += list(d["subs"].values())
    links = sum(len(s) for (_, s) in g.values())
    connected = [r for r in rows if r["discovery_ms"] >= 0 and r["count"] > 0]
    count = sum(r["count"] for r in connected)
    expected = sum(r["expected"] for r in connected)
    res = {
        "case": a.case, "rmw": a.rmw, "qos": "best_effort" if a.best_effort else "reliable",
        "nodes": len(g), "links": links, "planned_per_s": planned, "cpus": os.cpu_count(),
        "spawn_ms": round(spawn_ms), "crashed": missing_files,
        "connected": len(connected),
        "discovery_all_ms": round(max((r["discovery_ms"] for r in connected), default=-1)),
        "discovery_p50_ms": round(statistics.median([r["discovery_ms"] for r in connected])) if connected else -1,
        "lat_p50_us": round(statistics.median([r["p50_us"] for r in connected]), 1) if connected else -1,
        "lat_p99_worst_us": round(max((r["p99_us"] for r in connected), default=-1), 1),
        "lat_max_us": round(max((r["max_us"] for r in connected), default=-1), 1),
        "loss_pct": round(100 * (1 - count / expected), 3) if expected else 100.0,
        "cpu_cores": round(cpu / (statistics.mean(walls) if walls else a.duration), 2),
        "rss_mb": round(rss / 1024),
        "received_per_s": round(count / max(a.duration - a.warmup, 1)),
    }
    with open(f"{a.out}/results.jsonl", "a") as f:
        f.write(json.dumps(res) + "\n")
    print(f"{a.case:7s} {a.rmw:14s} connected {res['connected']}/{links}  discovery {res['discovery_all_ms']} ms  "
          f"p50 {res['lat_p50_us']} us  p99(worst) {res['lat_p99_worst_us']} us  loss {res['loss_pct']} %  "
          f"cpu {res['cpu_cores']} cores  rss {res['rss_mb']} MB", flush=True)


if __name__ == "__main__":
    main()
