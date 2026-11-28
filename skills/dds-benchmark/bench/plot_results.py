#!/usr/bin/env python3
"""results.jsonl (run.sh) -> dds-scaling.png and an animated dds-scaling.gif: how CPU, memory, worst latency and the
share of connected links grow with the number of processes, per RMW. Needs matplotlib and pillow.
    python3 plot_results.py out/<run>/results.jsonl [outdir]
"""
import json
import os
import statistics
import sys
from collections import defaultdict

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.animation import FuncAnimation, PillowWriter

BG, CARD, GRID, TEXT, MUTED = "#000F33", "#001A53", "#1E3A7A", "#FFFFFF", "#9FB0D6"
COLORS = {"fastdds": "#FF5C6C", "fastdds-local": "#FF9F43", "cyclone": "#4FD1C5", "cyclone-local": "#2ED47A"}
LABELS = {"fastdds": "Fast DDS (Jazzy default)", "fastdds-local": "Fast DDS, LOCALHOST",
          "cyclone": "CycloneDDS, default", "cyclone-local": "CycloneDDS, loopback config"}
CASES = ["small", "medium", "large", "xlarge"]

src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.dirname(os.path.abspath(src))
rows = [json.loads(l) for l in open(src) if l.strip()]
agg = defaultdict(dict)  # rmw -> case -> metrics (median of repeats)
for rmw in COLORS:
    for c in CASES:
        rs = [r for r in rows if r["rmw"] == rmw and r["case"] == c and r["qos"] == "reliable"]
        if not rs:
            continue
        m = lambda k: statistics.median(r[k] for r in rs)
        agg[rmw][c] = dict(nodes=rs[0]["nodes"], cpu=m("cpu_cores"), rss=m("rss_mb") / 1024,
                           p99=max(m("lat_p99_worst_us"), 1) / 1000, conn=100 * m("connected") / rs[0]["links"],
                           crashed=m("crashed"))
rmws = [r for r in COLORS if agg[r]]
PANELS = [("cpu", "CPU used (cores)", False), ("rss", "memory (GB)", False),
          ("p99", "worst-topic p99 latency (ms, log)", True), ("conn", "links connected (%)", False)]

fig, axes = plt.subplots(1, 4, figsize=(15, 4.4), facecolor=BG)
fig.subplots_adjust(left=0.04, right=0.99, top=0.80, bottom=0.2, wspace=0.28)
fig.suptitle("Same ROS 2 graph, different DDS: one process per node, 5 topics each at 50 Hz, 8 CPU cores\n× = some processes could not start; the value covers only those that ran",
             color=TEXT, fontsize=13, fontweight="bold", y=0.99)
nodes_all = sorted({v["nodes"] for r in rmws for v in agg[r].values()})


def draw(upto):
    for ax, (key, title, log) in zip(axes, PANELS):
        ax.clear()
        ax.set_facecolor(CARD)
        ax.set_title(title, color=MUTED, fontsize=11)
        ax.tick_params(colors=MUTED, labelsize=9)
        for s in ax.spines.values():
            s.set_color(GRID)
        ax.grid(color=GRID, linewidth=0.6)
        ax.set_xlim(0, max(nodes_all) * 1.08)
        ax.set_xlabel("processes (nodes)", color=MUTED, fontsize=9)
        if log:
            ax.set_yscale("log")
        vmax = max(v[key] for r in rmws for v in agg[r].values())
        ax.set_ylim((0.05, vmax * 3) if log else (0, vmax * 1.15 if key != "conn" else 105))
        for r in rmws:
            pts = sorted((v["nodes"], v[key], v["crashed"] > 0) for v in agg[r].values())
            pts = [p for p in pts if p[0] <= upto]
            ok = [p for p in pts if not p[2]]
            if ok:
                ax.plot([p[0] for p in ok], [p[1] for p in ok], "-o", color=COLORS[r], lw=2.4, ms=5, label=LABELS[r])
            bad = [p for p in pts if p[2]]
            if bad:  # some processes could not start: the value covers only the ones that ran
                seg = ([ok[-1]] if ok else []) + bad
                ax.plot([p[0] for p in seg], [p[1] for p in seg], "--", color=COLORS[r], lw=1.6)
                ax.plot([p[0] for p in bad], [p[1] for p in bad], "x", color=COLORS[r], ms=9, mew=2.5)
        if key == "conn":
            for r in rmws:
                for c, v in agg[r].items():
                    if v["nodes"] <= upto and v["crashed"] > 0:
                        ax.annotate(f"{int(v['crashed'])} processes\ncould not start", (v["nodes"], v["conn"]),
                                    xytext=(-70, -40), textcoords="offset points", color=COLORS[r], fontsize=8,
                                    arrowprops=dict(arrowstyle="->", color=COLORS[r]))
    axes[0].legend(loc="upper left", fontsize=8, facecolor=CARD, edgecolor=GRID, labelcolor=TEXT)


# Frames: the node count sweeps from 10 to the maximum, pausing at each measured point.
frames = []
for i, n in enumerate(nodes_all):
    lo = nodes_all[i - 1] if i else 0
    frames += [lo + (n - lo) * k / 6 for k in range(1, 7)] + [n] * 6
frames += [nodes_all[-1]] * 18
anim = FuncAnimation(fig, lambda f: draw(f), frames=frames, interval=120)
anim.save(f"{out}/dds-scaling.gif", writer=PillowWriter(fps=8), dpi=80)
draw(max(nodes_all))
fig.savefig(f"{out}/dds-scaling.png", dpi=110, facecolor=BG)
print(f"wrote {out}/dds-scaling.gif and .png")
