---
name: dds-benchmark
description: Measure which ROS 2 middleware (Fast DDS, the Jazzy default, or CycloneDDS, with and without a local-only config) and which QoS fit a car's stack - same graph of N processes, latency, loss, discovery time, CPU and memory; plus reliable vs best effort over a lossy WiFi-like link. Includes our measured results. Use when choosing or changing RMW_IMPLEMENTATION, when the stack gets slow as nodes are added, or before sending topics over WiFi.
---

# DDS and QoS: measured, not guessed

"Use CycloneDDS" is common advice. Here it is measured: the same ROS 2 graph on each middleware, from 10 to 100
processes, plus what QoS does to a scan on a lossy link. Run it on your own computer (Docker only) and compare.

![DDS scaling](results/2026-11-28-ryzen-8cores/dds-scaling.gif)

## Run it

```bash
cd skills/dds-benchmark/bench
./run.sh                                       # 5 cases x (fastdds, cyclone, cyclone-local), ~10 min, table at the end
REPEAT=2 CPUS=0-7 ./run.sh "small medium large xlarge" "fastdds fastdds-local cyclone cyclone-local"
./qos_link.sh                                  # reliable vs best effort over clean / 1 % / 5 % loss links, ~6 min
python3 plot_results.py out/<run>/results.jsonl   # charts + GIF (needs matplotlib)
```

- Everything runs in Docker on an **internal** network (`dds-bench`, no route out): no traffic reaches the car's or
  the lab's network. `CPUS=0-7` limits the cores, like a car computer.
- One process = one node = one DDS participant, as when a launch file starts every node as its own executable.
  Each node publishes 2-5 topics at 50 Hz (256 B, reliable, depth 10), each topic has 2-3 subscribers in other
  processes. `bigmsg`: 1 MB at 10 Hz (a point cloud) + 9 KB at 40 Hz (a 2D scan), 3 subscribers.
- Measured per run: links connected (subscriber got data), time until all were connected, latency p50 and the worst
  topic's p99, loss, CPU (sum of all processes), memory (sum of peak RSS). `bench/dds_bench/src/dds_bench.cpp` is the
  node, `bench/orchestrate.py` the graph.

## Our results (Ryzen 9 7950X limited to 8 cores, ROS 2 Jazzy, Fast DDS 2.14.7, CycloneDDS 0.10.5, median of 2 runs)

| processes | metric | Fast DDS (default) | Fast DDS + `LOCALHOST` | CycloneDDS default | CycloneDDS + [loopback config](bench/cyclonedds-local.xml) |
|---|---|---|---|---|---|
| 10 | CPU / memory | 0.13 cores / 0.28 GB | 0.12 / 0.28 | 0.14 / 0.15 | **0.09 / 0.16** |
| 10 | all connected after | 354 ms | 280 ms | 161 ms | **49 ms** |
| 30 | CPU / memory | 1.22 / 1.07 GB | 1.22 / 1.06 | 1.54 / 0.56 | **0.69 / 0.56** |
| 30 | p99 latency (worst topic) | 0.42 ms | 0.35 ms | 0.98 ms | 0.81 ms |
| 60 | CPU / memory | 4.30 / 2.85 GB | 3.08 / 2.55 | ✗ 28 processes failed | **2.08 / 1.36** |
| 60 | links connected | 100 % | **67 %** (also after 45 s) | ✗ | **100 %** |
| 60 | p99 latency | **85 ms** | 2.0 ms | ✗ | 2.3 ms |
| 100 | CPU / memory | **9.3 / 6.1 GB** (8 cores: saturated) | 6.6 / 4.5 | ✗ 68 processes failed | 5.1 / 2.8 |
| 100 | links connected | 69 % | 39 % | ✗ | **100 %** |
| 100 | p99 latency / all connected after | 385 ms / 23 s | 318 ms / 12 s | ✗ | 82 ms / 8.4 s |
| 4 (`bigmsg`) | 1 MB latency p50 / p99 | **0.30 ms** / 10.8 ms | 0.30 / 10.7 | 1.18 / 3.1 | 0.81 / **2.2** |

Full table: [results/2026-11-28-ryzen-8cores/results.md](results/2026-11-28-ryzen-8cores/results.md).

What we learned:

1. **Up to ~30 processes all four work.** CycloneDDS uses about half the memory; with the loopback config also about
   half the CPU and connects fastest.
2. **CycloneDDS's default stops at 32 processes per computer.** The ROS default config uses
   `ParticipantIndex auto` with `MaxAutoParticipantIndex 32`: the 33rd process fails to create its node. `ros2` CLI,
   rviz and rqt count too. Fix: a config with a larger `MaxAutoParticipantIndex` (ours: 200) — the loopback config
   here, the only setup with every link connected at 100 processes.
3. **Fast DDS grows steeply.** From 30 to 100 processes: CPU 1.2 → 9.3 cores, memory 1.1 → 6.1 GB, worst p99
   0.4 → 385 ms, and 31 % of the links still not connected after 20 s. This is the "it got much worse with more nodes"
   that teams see.
4. **Fast DDS with `ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST` misses links** from 60 processes (67 %, unchanged after
   45 s). We did not find the fix yet; do not rely on it for large graphs without checking `ros2 topic info -v`.
5. **Large messages:** Fast DDS (shared memory) delivers 1 MB faster at the median, CycloneDDS has the shorter tail.
6. Even the best setup costs 5 cores at 100 processes. Fewer processes (composing nodes into one process) is the other
   lever; not measured here.

**Our choice for cars:** CycloneDDS with the loopback config ([`ros2-dds-qos`](../ros2-dds-qos/SKILL.md)), and keep
the process count well below where your computer saturates. Measure on your car: `CPUS` to match it, or run on it.

## QoS over a lossy link (WiFi-like)

A car container publishes a 2D scan (9 KB, 40 Hz) and odometry (700 B, 50 Hz) to a laptop container; Linux netem adds
2 ms ± 1 ms delay and packet loss on both sides (WiFi-like). Both middlewares show the same pattern; CycloneDDS's
reliable tail is shorter for small messages (odometry p99 at 1 % loss: 25 ms vs 137 ms):

![QoS over a lossy link](results/2026-11-28-qos-link/qos-link.png)

| link | QoS | scan arrives | scan p99 | odometry arrives | odometry p99 |
|---|---|---|---|---|---|
| clean | either | 100 % | 0.1 ms | 100 % | 0.1 ms |
| 1 % loss | reliable | 99.9 % | **136-242 ms** | 100 % | 25-137 ms |
| 1 % loss | best effort | **92-93 %** | 3.1 ms | 99 % | 3.0 ms |
| 5 % loss | reliable | 95-96 % | **233-253 ms** | 100 % | 106-176 ms |
| 5 % loss | best effort | **68-69 %** | 3.1 ms | 95-96 % | 3.1 ms |

(ranges = Fast DDS and CycloneDDS; [all numbers](results/2026-11-28-qos-link/qos.txt))

1. **Reliable turns 1 % loss into 100-250 ms latency spikes**: a lost packet waits for the retransmission, and the
   messages behind it wait too. Even with depth 10, 4-5 % of scans are dropped at 5 % loss (the queue overflows while
   waiting).
2. **Best effort keeps the latency, but large messages multiply the loss**: a 9 KB scan is about 7 IP fragments, losing
   any one loses the scan: 1 % packet loss → 7-8 % of scans lost, 5 % → 31 % (1 − 0.95⁷ ≈ 30 %).
3. So: **do not stream raw sensor topics over WiFi.** Send small, already-reduced data, best effort, newest wins
   (`viewer-isolation`); keep reliable for rare, small messages (events, commands with their own timeout).

Measured on one computer with netem, not over a real WiFi; real WiFi loss comes in bursts, which hurts reliable
more. For the WiFi link itself (power save on vs off) see `wifi-low-latency`.

## Check

`run.sh` ends with the table; `connected` must be all links for the setup you choose, at a process count above your
stack's (count: `ros2 node list | wc -l`, processes: `ps -e | grep -c ros`).
