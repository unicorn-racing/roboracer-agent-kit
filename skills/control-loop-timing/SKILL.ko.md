---
name: control-loop-timing
description: 차의 control loop가 제때 돌게 한다. 100 Hz 제어기가 tick을 놓치는 원인(같은 executor의 무거운 일, Python의 GIL, 바쁜 CPU)과 고치는 법(callback group, 프로세스 나누기, native 코드, SCHED_FIFO)을 다루고, Docker에서 돌리는 benchmark와 우리가 잰 결과도 들어 있다. 제어기가 흔들릴 때, 명령이 몰려서 올 때, 차를 모는 node에 일을 더 넣기 전에 쓴다.
---

# Control loop 타이밍

100 Hz 제어기는 10 ms마다 돌아야 한다. 30 ms 늦게 돌면 차는 30 ms 동안 지난 명령으로 달린다.
6 m/s에서 0.18 m다. 원인은 보통 우리 node 안에 있고, 한 번 재고 나면 고치기 쉽다.

![loop timing](results/2026-11-29-ryzen-4cores/loop-timing.png)

## 돌리기

```bash
cd bench && ./loop_timing.sh              # 9 scenarios x 20 s, 4 cores (CPUS=0-3), ~3.5 min
python3 plot_loop.py out/loop-<time>/loop.jsonl
```

100 Hz timer가 실제로 언제 도는지 기록한다(C++: `bench/rr_bench/src/loop_bench.cpp`, Python: `bench/loop_bench.py`).
몇몇 시나리오는 **같은 node**에 timer를 하나 더 둔다. 이 timer는 10 Hz로 30 ms씩 CPU 일을 한다(지도 갱신, planner
한 단계, scan 필터). 실제 node처럼 executor는 자기 thread에서 `spin()`으로 돌린다.

## 우리 결과 (Ryzen 9 7950X를 4코어로 제한, ROS 2 Jazzy, 각각 20 s 한 번)

| 시나리오 | 10 ms에서 벗어난 정도 p99 | 최대 | 놓친 tick |
|---|---|---|---|
| C++ 혼자 | 0.22 ms | 4.6 ms | 0 % |
| C++ + 30 ms 일, single-threaded executor | **31.6 ms** | 31.7 ms | **30 %** |
| C++ + 30 ms 일, multi-threaded executor + timer마다 callback group 하나 | **1.0 ms** | 3.0 ms | 0 % |
| Python 혼자 | 0.04 ms | 0.5 ms | 0 % |
| Python + 30 ms 일, single-threaded executor | **20.2 ms** | 20.3 ms | **20 %** |
| Python + 30 ms 일, multi-threaded + callback group | **15.6 ms** | 18.1 ms | **10 %** |
| C++ 혼자, CPU 꽉 참 (코어마다 바쁜 프로세스 2개) | 2.9 ms | 2.9 ms | 0 % |
| C++ 혼자, CPU 꽉 참, `SCHED_FIFO` priority 80 | **0.014 ms** | 0.03 ms | 0 % |
| Python 혼자, CPU 꽉 참 | 2.3 ms | 3.4 ms | 0 % |

전체 출력: [results/2026-11-29-ryzen-4cores/loop.txt](results/2026-11-29-ryzen-4cores/loop.txt).

알게 된 것:

1. **느린 callback 하나가 node의 다른 callback을 모두 멈춘다.** single-threaded executor(`rclcpp::spin` /
   `rclpy.spin`의 기본값)에서 그렇다. 100 Hz loop가 31.6 ms를 기다렸고 tick의 30 %를 놓쳤다.
2. **C++에서는 multi-threaded executor와 일마다 callback group 하나로 고쳐진다** (p99 1.0 ms, 놓친 tick 없음).
3. **Python에서는 고쳐지지 않는다.** 순수 Python 일은 GIL을 쥐고 있어서 두 번째 thread가 제어기를 돌리지 못한다
   (p99 15.6 ms, 10 % 놓침). 무거운 Python 일은 다른 **프로세스**로, GIL을 놓는 numpy 호출로, 또는
   native 코드로 옮긴다. 제어기 node는 가볍게 둔다.
4. **CPU가 바쁘면 가벼운 loop도 ~3 ms 늦는다.** `SCHED_FIFO`를 쓰면 0.014 ms로 돌아온다. 차를 모는 주기적이고
   잠자는 loop 몇 개에만 쓴다. busy-loop를 돌 수 있는 node에는 절대 쓰지 않는다(컴퓨터의 다른 일이 굶는다).
5. 우리 스택에서도 쟀다. SLAM graph를 scan callback 안에서 바로 돌리면 scan 지연이 0.5-1.4 s였다. worker
   thread로 옮기니 최대 10 ms였다(racestack `docs/slam/RESULTS.md`).

## 고치는 법

```cpp
// C++: give each periodic job its own callback group and spin a MultiThreadedExecutor
auto ctrl_group = create_callback_group(rclcpp::CallbackGroupType::MutuallyExclusive);
auto map_group  = create_callback_group(rclcpp::CallbackGroupType::MutuallyExclusive);
control_timer_ = create_wall_timer(10ms, [this] { control(); }, ctrl_group);
map_timer_     = create_wall_timer(100ms, [this] { update_map(); }, map_group);
// main: rclcpp::executors::MultiThreadedExecutor ex; ex.add_node(node); ex.spin();
```

- `MultiThreadedExecutor`로 loop 안에서 `spin_once()`를 부르지 않는다. `spin()`만 여러 thread를 쓴다(우리
  benchmark가 처음에 이 실수를 했고, 바로잡기 전까지는 고친 것이 효과가 없어 보였다).
- root 없이 real-time priority 쓰기: 사용자에게 한 번 허용하고(`/etc/security/limits.d/90-rtprio.conf`:
  `<user> - rtprio 90`), 다시 로그인한 뒤 `chrt -f 80 ros2 run <pkg> <controller>`. Docker에서는
  `--cap-add SYS_NICE --ulimit rtprio=99`.
- 자기 node를 잰다. 명령 topic의 주기(`ros2 topic hz /drive`가 min/max/std dev를 보여 준다)나,
  callback 시간은 `ros2_tracing`으로 잰다.

## 확인

`ros2 topic hz <command topic> --window 500`: 스택 전체가 도는 동안(SLAM, planner, 기록, viewer 연결) 최대 간격이
주기의 ~1.5배 안에 머문다.
