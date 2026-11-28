---
name: ros2-dds-qos
description: ROS 2 networking and QoS for a race car - keep DDS on the car (loopback), or share it safely over WiFi with a unique domain and unicast peers; kernel buffers for DDS; QoS that matches (best effort sensors, transient local maps and static TF, depth 1 commands with timeouts); debugging "no data" and lag. Use when topics do not arrive, arrive late, other teams' topics show up, or the WiFi chokes on ROS traffic.
---

# ROS 2: DDS scope, buffers, QoS

## 1. Decide where DDS traffic goes

**Recommended: ROS stays on the car.** All nodes on the car talk over loopback; the laptop gets data through a
purpose-built bridge (`viewer-isolation`). WiFi then carries a few kB/s instead of every scan and point cloud, and
other teams' ROS graphs cannot reach yours.

- CycloneDDS loopback only: [examples/cyclonedds-local.xml](examples/cyclonedds-local.xml),
  `export CYCLONEDDS_URI=file:///path/cyclonedds-local.xml` for **every** node (and `ros2` CLI) on the car.
- Or, Jazzy and newer: `export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST` (Humble: `ROS_LOCALHOST_ONLY=1`).
- Check from another computer on the same WiFi, same domain: `ros2 topic list` shows none of the car's topics.
  A stronger test: publish a test topic from the laptop and confirm the car does not see it either.

**If you share ROS over WiFi** (laptop RViz on the car's graph):

- A **unique `ROS_DOMAIN_ID` per car** (0-101 is safe on Linux). At events dozens of cars share one WiFi; default
  domain 0 with multicast discovery mixes teams' topics.
- Multicast over WiFi is slow and often filtered: disable it and list peers ([examples/cyclonedds-peers.xml](examples/cyclonedds-peers.xml)).
- Never stream `PointCloud2` or full-rate images over WiFi; throttle (`ros2 run topic_tools throttle messages /scan 5 /scan_slow`).
- Do not hard-code the WiFi interface name (`wlp9s0`) in a shared config: use the address or let CycloneDDS choose.

**Which middleware.** Measured in [`dds-benchmark`](../dds-benchmark/SKILL.md) (10-100 processes): CycloneDDS with
the loopback config used half the memory of Fast DDS (the Jazzy default) and stayed connected at 100 processes, where
Fast DDS used 9 cores and 6 GB with a 385 ms p99. **CycloneDDS's default config allows only 32 ROS processes per
computer** (`MaxAutoParticipantIndex 32`; the 33rd fails to create its node, `ros2` CLI and rviz count too): the
loopback config raises it to 200. `export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp` everywhere, including the laptop.

## 2. Kernel buffers for DDS

Ubuntu's default socket buffer (~208 kB) is smaller than what CycloneDDS asks for; large messages drop.
[examples/60-ros2-dds.conf](examples/60-ros2-dds.conf) → `/etc/sysctl.d/`, `sudo sysctl --system`:

```
net.core.rmem_max=2147483647
net.core.wmem_max=2147483647
net.ipv4.ipfrag_time=3
net.ipv4.ipfrag_high_thresh=134217728
```

(the last two: drop incomplete fragmented UDP messages fast instead of filling memory; from the ROS 2 DDS tuning
guide). Put the file in `/etc/sysctl.d/`, not appended to `/etc/sysctl.conf`, so it can be found and removed.

In a CycloneDDS config, request a buffer with `<SocketReceiveBufferSize max="10MB"/>`. **Not `min="10MB"`**: with
`min`, every node fails to start ("error creating node: error not set") on a machine whose `rmem_max` is smaller. We
reproduced this with `rmem_max` = 4 MB.

## 3. QoS that matches

| Data | Publisher QoS (typical) | Subscribe with | Why |
|---|---|---|---|
| lidar, IMU, camera, odometry streams | best effort (`SensorDataQoS`) | **best effort**, depth 1-5 | a reliable subscriber does **not** match a best-effort publisher: no data at all |
| `/map`, `/tf_static`, `robot_description` | reliable + **transient local** | reliable + **transient local**, depth 1 | latched: a node started later still gets the last message |
| drive commands (`ackermann_cmd`) | reliable or best effort, **depth 1** | depth 1 | never queue old commands; the receiver times out stale ones |
| events, state strings | reliable, depth 10-50 | reliable | rare and must arrive |

- Mismatch symptoms: `ros2 topic hz` shows nothing in one process while another sees data; a warning "incompatible
  QoS" in the log. `ros2 topic info -v /scan` prints the QoS of every publisher and subscriber.
- RViz: set the display's Reliability to **Best Effort** for `/scan`, or it shows nothing; Durability to
  **Transient Local** for `/map`.
- CLI: `ros2 topic echo /scan --qos-reliability best_effort`; `--qos-durability transient_local` for latched topics.
- **Safety timeouts are your job, not QoS's.** A drive command must expire by arrival time on a steady clock in the
  node that drives the motor (no command for 0.2-0.5 s → zero). Message stamps and `use_sim_time` cannot be trusted to
  keep a command alive or kill it.
- Reliable + large messages + lossy WiFi = retransmissions and growing latency. Streams are best effort.
- Deep queues (`keep_last(100)`) on reliable topics add latency when the subscriber is slow; use small depths for
  anything real-time.

Code: [examples/qos_examples.py](examples/qos_examples.py) (rclpy), the same names exist in rclcpp
(`rclcpp::SensorDataQoS()`, `rclcpp::QoS(1).transient_local()`).

## 4. Time stamps

Stamp a message at measurement time. Know each sensor's convention: a Livox Mid-360 frame is stamped at the **start**
of its 100 ms accumulation (a SLAM node then sees every scan "100 ms late"); some lidar drivers stamp on arrival. Measure
the offset (see `lidar-imu-setup`) and correct it in one place.

## 5. Debug kit

```bash
ros2 doctor --report | head -40                 # middleware, domain, network interfaces
ros2 topic info -v <topic>                       # who publishes, who subscribes, with which QoS
ros2 topic hz <topic>; ros2 topic bw <topic>     # rate and bandwidth
ros2 topic delay <topic>                         # now - header.stamp (needs synced clocks)
echo $RMW_IMPLEMENTATION $ROS_DOMAIN_ID $CYCLONEDDS_URI $ROS_AUTOMATIC_DISCOVERY_RANGE
```
A node that sees no topics at all usually has a different `ROS_DOMAIN_ID`, `RMW_IMPLEMENTATION` or DDS config than
the others: print them in every terminal, container and launch file.
