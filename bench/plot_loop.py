#!/usr/bin/env python3
"""loop.jsonl (loop_timing.sh) -> loop-timing.png: p99 and max deviation of a 100 Hz control loop per scenario.
    python3 plot_loop.py out/loop-<time>/loop.jsonl [outdir]
"""
import json, os, sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

BG, CARD, GRID, TEXT, MUTED = "#000F33", "#001A53", "#1E3A7A", "#FFFFFF", "#9FB0D6"
GOOD, BAD, WARN = "#2ED47A", "#FF5C6C", "#FFD166"
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.dirname(os.path.abspath(src))
rows = [json.loads(l) for l in open(src) if l.strip()]
fig, ax = plt.subplots(figsize=(12, 5.4), facecolor=BG)
fig.subplots_adjust(left=0.36, right=0.97, top=0.86, bottom=0.12)
ax.set_facecolor(CARD)
for s in ax.spines.values():
    s.set_color(GRID)
ax.tick_params(colors=MUTED, labelsize=9)
ax.grid(axis="x", color=GRID, linewidth=0.6)
ys = list(range(len(rows)))[::-1]
for y, r in zip(ys, rows):
    p99 = max(r["dev_p99_ms"], 0.005)
    col = BAD if p99 > 5 else WARN if p99 > 0.5 else GOOD
    ax.barh(y, p99, color=col, height=0.6)
    lost = 100 * (1 - r["ticks"] / r["expected"])
    ax.text(p99 * 1.15, y, f"p99 {r['dev_p99_ms']:.3g} ms" + (f" · {lost:.0f} % ticks lost" if lost > 1 else ""),
            va="center", color=TEXT, fontsize=9)
ax.set_yticks(ys, [r["case"] for r in rows], color=TEXT, fontsize=9)
ax.set_xscale("log")
ax.set_xlim(0.004, 400)
ax.set_xlabel("deviation of the tick interval from 10 ms, p99 (ms, log)", color=MUTED)
fig.suptitle("A 100 Hz control loop: what blocks it and what fixes it (4 CPU cores)", color=TEXT, fontsize=13, fontweight="bold")
fig.savefig(f"{out}/loop-timing.png", dpi=110, facecolor=BG)
print(f"wrote {out}/loop-timing.png")
