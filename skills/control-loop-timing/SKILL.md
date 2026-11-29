---
name: control-loop-timing
description: Keep the car's control loop on time - what makes a 100 Hz controller miss ticks (heavy work on the same executor, Python's GIL, a busy CPU) and what fixes it (callback groups, separate processes, native code, SCHED_FIFO), with a benchmark you can run in Docker and our measured results. Use when the controller jitters, commands arrive in bursts, or before putting more work into a node that drives the car.
---

# Control loop timing

A controller at 100 Hz should run every 10 ms. When it runs 30 ms late, the car drives 30 ms on an old command:
at 6 m/s that is 0.18 m. The usual causes are inside our own nodes, and they are cheap to fix once measured.

![loop timing](results/2026-11-29-ryzen-4cores/loop-timing.png)

## Run it

```bash
cd bench && ./loop_timing.sh              # 9 scenarios x 20 s, 4 cores (CPUS=0-3), ~3.5 min
python3 plot_loop.py out/loop-<time>/loop.jsonl
```

A timer at 100 Hz records when it really runs (C++: `bench/rr_bench/src/loop_bench.cpp`, Python: `bench/loop_bench.py`).
Some scenarios add a second timer in the **same node** that does 30 ms of CPU work at 10 Hz (a map update, a planner
step, a scan filter). Executors are spun with `spin()` in their own thread, as real nodes do.

## Our results (Ryzen 9 7950X limited to 4 cores, ROS 2 Jazzy, one 20 s run each)

| Scenario | p99 deviation from 10 ms | max | ticks lost |
|---|---|---|---|
| C++ alone | 0.22 ms | 4.6 ms | 0 % |
| C++ + 30 ms work, single-threaded executor | **31.6 ms** | 31.7 ms | **30 %** |
| C++ + 30 ms work, multi-threaded executor + one callback group per timer | **1.0 ms** | 3.0 ms | 0 % |
| Python alone | 0.04 ms | 0.5 ms | 0 % |
| Python + 30 ms work, single-threaded executor | **20.2 ms** | 20.3 ms | **20 %** |
| Python + 30 ms work, multi-threaded + callback groups | **15.6 ms** | 18.1 ms | **10 %** |
| C++ alone, CPU fully loaded (2 busy processes per core) | 2.9 ms | 2.9 ms | 0 % |
| C++ alone, CPU fully loaded, `SCHED_FIFO` priority 80 | **0.014 ms** | 0.03 ms | 0 % |
| Python alone, CPU fully loaded | 2.3 ms | 3.4 ms | 0 % |

Full output: [results/2026-11-29-ryzen-4cores/loop.txt](results/2026-11-29-ryzen-4cores/loop.txt).

What we learned:

1. **One slow callback stalls every other callback of the node** on a single-threaded executor (the default of
   `rclcpp::spin` / `rclpy.spin`): the 100 Hz loop waited 31.6 ms and 30 % of its ticks were lost.
2. **In C++, a multi-threaded executor with one callback group per job fixes it** (p99 1.0 ms, no tick lost).
3. **In Python it does not**: pure-Python work holds the GIL, so the second thread cannot run the controller
   (p99 15.6 ms, 10 % lost). Move heavy Python work to another **process**, to numpy calls that release the GIL, or
   to native code; keep the controller's node light.
4. **A busy CPU delays even a light loop by ~3 ms**; `SCHED_FIFO` brings it back to 0.014 ms. Use it for the few
   periodic, sleeping loops that drive the car, never for a node that can busy-loop (it would starve the computer).
5. Measured in our stack too: running the SLAM graph inline in the scan callback gave 0.5-1.4 s scan latency; on a
   worker thread, max 10 ms (racestack `docs/slam/RESULTS.md`).

## Fixes

```cpp
// C++: give each periodic job its own callback group and spin a MultiThreadedExecutor
auto ctrl_group = create_callback_group(rclcpp::CallbackGroupType::MutuallyExclusive);
auto map_group  = create_callback_group(rclcpp::CallbackGroupType::MutuallyExclusive);
control_timer_ = create_wall_timer(10ms, [this] { control(); }, ctrl_group);
map_timer_     = create_wall_timer(100ms, [this] { update_map(); }, map_group);
// main: rclcpp::executors::MultiThreadedExecutor ex; ex.add_node(node); ex.spin();
```

- Do not call `spin_once()` in a loop with a `MultiThreadedExecutor`: only `spin()` uses its threads (our benchmark
  made this mistake first, and the fix showed no effect until it was corrected).
- Real-time priority without root: allow it for the user once (`/etc/security/limits.d/90-rtprio.conf`:
  `<user> - rtprio 90`), log in again, then `chrt -f 80 ros2 run <pkg> <controller>`. In Docker:
  `--cap-add SYS_NICE --ulimit rtprio=99`.
- Measure your own nodes: the period of the command topic (`ros2 topic hz /drive` shows min/max/std dev), or
  `ros2_tracing` for callback durations.

## Check

`ros2 topic hz <command topic> --window 500`: the max interval stays within ~1.5 periods while the full stack runs
(SLAM, planner, recording, viewer connected).
