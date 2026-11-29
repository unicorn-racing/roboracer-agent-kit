#!/usr/bin/env python3
"""loop_bench.py: the same test as loop_bench (C++), in rclpy. A timer at --hz records when it really runs; an
optional second timer does --heavy-ms of pure-Python CPU work at --heavy-hz, on a single-threaded executor or (--mt)
a multi-threaded one with one callback group per timer. Pure-Python work holds the GIL, so --mt does not help it.
    python3 loop_bench.py --hz 100 --duration 20 [--heavy-ms 30 --heavy-hz 10] [--mt] --out loop.json
"""
import argparse
import json
import threading
import time

import rclpy
from rclpy.callback_groups import MutuallyExclusiveCallbackGroup
from rclpy.executors import MultiThreadedExecutor, SingleThreadedExecutor

ap = argparse.ArgumentParser()
ap.add_argument("--hz", type=float, default=100)
ap.add_argument("--duration", type=float, default=20)
ap.add_argument("--heavy-ms", type=float, default=0)
ap.add_argument("--heavy-hz", type=float, default=10)
ap.add_argument("--mt", action="store_true")
ap.add_argument("--out", default="loop.json")
a = ap.parse_args()

rclpy.init()
node = rclpy.create_node("loop_bench_py")
ticks = []
g_ctrl = MutuallyExclusiveCallbackGroup() if a.mt else None
g_heavy = MutuallyExclusiveCallbackGroup() if a.mt else None
node.create_timer(1.0 / a.hz, lambda: ticks.append(time.monotonic_ns()), callback_group=g_ctrl)


def heavy():
    end = time.perf_counter() + a.heavy_ms / 1000
    x = 0.0
    while time.perf_counter() < end:   # CPU-bound pure Python: holds the GIL
        x += (x + 1.0) ** 0.5


if a.heavy_ms > 0:
    node.create_timer(1.0 / a.heavy_hz, heavy, callback_group=g_heavy)
ex = MultiThreadedExecutor(num_threads=2) if a.mt else SingleThreadedExecutor()
ex.add_node(node)
# spin() in its own thread, as a real node would (the multi-threaded executor uses its pool only in spin()).
t = threading.Thread(target=ex.spin, daemon=True)
t.start()
time.sleep(a.duration)
ex.shutdown(timeout_sec=1.0)
rclpy.try_shutdown()

period = 1000.0 / a.hz
dev = sorted(abs((ticks[i] - ticks[i - 1]) / 1e6 - period) for i in range(1, len(ticks)))
pct = lambda q: dev[min(len(dev) - 1, int(q * len(dev)))] if dev else -1
json.dump(dict(lang="python", hz=a.hz, ticks=len(ticks), expected=int(a.hz * a.duration), dev_p50_ms=pct(0.5),
               dev_p99_ms=pct(0.99), dev_max_ms=dev[-1] if dev else -1,
               late_pct=100.0 * sum(d > 0.5 * period for d in dev) / max(len(dev), 1)), open(a.out, "w"))
