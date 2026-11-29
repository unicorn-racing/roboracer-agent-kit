#!/usr/bin/env python3
"""qos.jsonl (qos_link.sh) -> qos-link.png: share of messages that arrive and p99 latency, reliable vs best effort,
per link quality, for the 9 KB scan and the 700 B odometry. Needs matplotlib.
    python3 plot_qos.py out/qos-<time>/qos.jsonl [outdir]
"""
import json
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

BG, CARD, GRID, TEXT, MUTED = "#000F33", "#001A53", "#1E3A7A", "#FFFFFF", "#9FB0D6"
SERIES = [("fastdds", "reliable", "#FF5C6C", "Fast DDS · reliable"), ("fastdds", "best_effort", "#FF9F43", "Fast DDS · best effort"),
          ("cyclone", "reliable", "#4FD1C5", "CycloneDDS · reliable"), ("cyclone", "best_effort", "#2ED47A", "CycloneDDS · best effort")]
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.dirname(os.path.abspath(src))
rows = [json.loads(l) for l in open(src) if l.strip()]
links = list(dict.fromkeys(r["link"] for r in rows))
names = {l: ("clean" if l == "clean" else l.replace("delay ", "").replace(" loss ", ", loss ")) for l in links}

fig, axes = plt.subplots(2, 2, figsize=(13, 7.2), facecolor=BG)
fig.subplots_adjust(left=0.07, right=0.99, top=0.84, bottom=0.08, hspace=0.42, wspace=0.18)
fig.suptitle("Over a lossy link (car container -> laptop container, netem on both): reliable vs best effort",
             color=TEXT, fontsize=13, fontweight="bold")
for row, (topic, label) in enumerate([("/scan", "2D scan, 9 KB at 40 Hz (≈7 IP fragments)"), ("/odom", "odometry, 700 B at 50 Hz")]):
    for col, (key, title, log) in enumerate([("arrived_pct", "messages that arrive (%)", False), ("p99_us", "p99 latency (ms, log)", True)]):
        ax = axes[row][col]
        ax.set_facecolor(CARD)
        ax.set_title(f"{label} · {title}", color=MUTED, fontsize=10)
        ax.tick_params(colors=MUTED, labelsize=9)
        for s in ax.spines.values():
            s.set_color(GRID)
        ax.grid(axis="y", color=GRID, linewidth=0.6)
        w = 0.2
        for k, (rmw, qos, color, name) in enumerate(SERIES):
            xs, ys = [], []
            for i, l in enumerate(links):
                m = [r for r in rows if r["link"] == l and r["rmw"] == rmw and r["qos"] == qos and r["topic"] == topic]
                if m:
                    xs.append(i + (k - 1.5) * w)
                    ys.append(m[0][key] / (1000 if key == "p99_us" else 1))
            bars = ax.bar(xs, ys, w * 0.92, color=color, label=name)
            for x, y in zip(xs, ys):
                ax.text(x, y, f"{y:.0f}" if key == "arrived_pct" else f"{y:.1f}", ha="center", va="bottom",
                        color=TEXT, fontsize=7)
        ax.set_xticks(range(len(links)), [names[l] for l in links], color=MUTED)
        if log:
            ax.set_yscale("log")
        else:
            ax.set_ylim(0, 112)
h, l = axes[0][0].get_legend_handles_labels()
fig.legend(h, l, loc="upper center", bbox_to_anchor=(0.5, 0.945), ncol=4, fontsize=9, facecolor=BG, edgecolor=BG, labelcolor=TEXT)
fig.savefig(f"{out}/qos-link.png", dpi=110, facecolor=BG)
print(f"wrote {out}/qos-link.png")
