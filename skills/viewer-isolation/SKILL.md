---
name: viewer-isolation
description: Design remote viewers, dashboards and start/stop panels for a race car so that they can never slow, block or stop the car's stack - ROS stays on the car, a read-only bridge sends compact telemetry, latest-wins per viewer, stack processes independent of the panel, fail-closed driving. Use when adding RViz/Foxglove/a web panel/telemetry over WiFi, or when the car stutters while someone watches it.
---

# Viewers that cannot hurt the car

## The rule

**The car must drive the same whether 0, 1 or 5 people watch it, and whether the WiFi, the laptop or the panel dies.**
Every design choice below follows from that. It is how UNICORN Racing's Pitwall viewer and Control Board work
(tested on a car: viewer and panel killed with SIGKILL while driving; the drive command and the pose kept their rates).

## 1. Keep ROS on the car

DDS on loopback (`ros2-dds-qos`). The laptop is not a ROS participant: no discovery traffic, no reliable-QoS
back-pressure from a slow WiFi reader, no cross-talk with other teams. The only ports on the network are the ones you
built for viewers (ours: TCP telemetry, HTTP panel, UDP beacon).

## 2. A bridge built for the link

One node on the car subscribes (best effort) to what viewers need and sends a compact stream:

- **Pick and shrink**: pose and speeds as floats, a scan downsampled to a few hundred ranges in mm (`u16`), the map
  once (run-length encoded) and only when it changes. Ours: ~4-16 kB/s for a full race view; the same data as raw ROS
  messages is hundreds of kB/s.
- **Rate-limit per message kind** (car state 50 Hz, stack state 10 Hz, scan 5 Hz).
- **Latest wins, per viewer**: each viewer has a slot per kind; a slow viewer gets fewer, newer frames, and the bridge
  never queues or blocks for it. Never let the publisher wait on a socket.
- **Read-only on ROS.** If viewers may command something (initial pose, start/stop), each command is an explicit,
  authenticated (token) action, refused when unsafe (e.g. while the car moves), and the publisher exists only when the
  command is enabled.
- Separate links for separate jobs: telemetry and the control panel on different connections, so a large panel
  request never delays telemetry.
- Measure the link from the viewer (RTT, frame age, drops) and show it; do not add probe traffic on the car side.

If you use Foxglove/RViz anyway: run `foxglove_bridge` on the car with a topic whitelist and throttled topics, never
point clouds at full rate, and keep the car's own DDS on loopback.

## 3. The stack does not depend on the panel

For a panel that starts and stops parts of the stack:

- Each module runs in **its own session and process group** (`setsid`), with output to a **log file**, not a pipe:
  when the panel dies, nothing gets SIGHUP or SIGPIPE.
- A **state file per module** (process group, start time, command) lets a restarted panel adopt running modules.
- Stopping = SIGINT to the group, then SIGTERM, then SIGKILL, with timeouts.
- The panel runs as a guest (e.g. `docker exec` into the long-lived stack container); killing it changes nothing.
- The panel publishes nothing on its own: only when a person presses a button.

## 4. Fail closed, locally

Losing the link must not need a message from the laptop to stop the car. The car's own drive gate zeroes the command
when its inputs go stale (deadman button released, command older than ~0.2-0.5 s, sensors stale). The motor controller
has its own timeout too (`vesc-setup`). A "stop" button in a viewer is a convenience, never the safety system.

## 5. Find the car without its address

A small UDP broadcast every 2 s on each interface (car name, ports, sim/real) lets a viewer list cars and connect by
name, on the team router, on the car's hotspot or a wired link. Read-only, fire-and-forget.

## Check

- Kill the viewer and the panel (`kill -9`) while the stack runs: `ros2 topic hz` of the drive command and the pose
  on the car do not change.
- Pull the laptop's WiFi: the car keeps its state; the viewer shows "offline" and reconnects by itself.
- Watch CPU of the bridge with 3 viewers connected: a few % of one core.
- `ros2 topic list` from the laptop (same domain) shows nothing: ROS did not leave the car.
