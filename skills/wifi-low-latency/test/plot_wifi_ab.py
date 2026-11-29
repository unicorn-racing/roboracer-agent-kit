#!/usr/bin/env python3
"""wifi_ab_out/ (wifi_ab.sh) -> wifi-ab.png and an animated wifi-ab.gif: every ping, power save off / on / off,
for the sparse traffic (one ping every 0.2 s), drawn as it arrives. Needs matplotlib and pillow.
    python3 plot_wifi_ab.py wifi_ab_out [outdir]
"""
import glob
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.animation import FuncAnimation, PillowWriter

BG, CARD, GRID, TEXT, MUTED = "#000F33", "#001A53", "#1E3A7A", "#FFFFFF", "#9FB0D6"
COL = {"off": "#2ED47A", "on": "#FF5C6C"}
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else src
traffic = os.environ.get("TRAFFIC", "sparse")

segs = []  # (label, mode, [ms])
for f in sorted(glob.glob(f"{src}/*_{traffic}.txt")):
    k, mode = os.path.basename(f).split("_")[:2]
    ms = [float(l.split()[1]) for l in open(f) if l.strip()]
    segs.append((f"power save {mode}" + (" (again)" if k == "3" else ""), mode, ms))
if not segs:
    sys.exit(f"no {traffic} files in {src}")
ymax = max(max(s[2]) for s in segs) * 1.15
pct = lambda v, q: sorted(v)[min(len(v) - 1, int(q * len(v)))]

fig, axes = plt.subplots(1, len(segs), figsize=(14, 4.2), facecolor=BG, sharey=True)
fig.subplots_adjust(left=0.05, right=0.99, top=0.80, bottom=0.14, wspace=0.08)
fig.suptitle(f"WiFi power save, measured on our car: ping to the router every {'200 ms' if traffic == 'sparse' else '20 ms'}",
             color=TEXT, fontsize=13, fontweight="bold")


def draw(frac):
    for ax, (label, mode, ms) in zip(axes, segs):
        ax.clear()
        ax.set_facecolor(CARD)
        for s in ax.spines.values():
            s.set_color(GRID)
        ax.tick_params(colors=MUTED, labelsize=9)
        ax.grid(color=GRID, linewidth=0.6)
        ax.set_ylim(0, ymax)
        ax.set_xlim(0, len(ms))
        n = max(1, int(len(ms) * frac))
        v = ms[:n]
        ax.plot(range(n), v, color=COL[mode], lw=1.2)
        ax.set_title(f"{label}\np50 {pct(v, .5):.1f} ms · p99 {pct(v, .99):.1f} ms · max {max(v):.1f} ms",
                     color=COL[mode], fontsize=10)
        ax.set_xlabel("ping #", color=MUTED, fontsize=9)
    axes[0].set_ylabel("round trip (ms)", color=MUTED)


frames = [i / 40 for i in range(1, 41)] + [1.0] * 15
anim = FuncAnimation(fig, draw, frames=frames, interval=100)
anim.save(f"{out}/wifi-ab.gif", writer=PillowWriter(fps=10), dpi=80)
draw(1.0)
fig.savefig(f"{out}/wifi-ab.png", dpi=110, facecolor=BG)
print(f"wrote {out}/wifi-ab.gif and .png")
