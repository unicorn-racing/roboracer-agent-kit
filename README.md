# RoboRacer agent kit

**[한국어](README.ko.md)**

Setup know-how for 1/10 autonomous race cars (RoboRacer / F1TENTH), written for **your AI agent** (Claude Code,
Codex, Cursor, ...) to read and apply to your car. From UNICORN Racing (HMCLab, UNIST).

We used to ship one script that installed everything. It broke on almost every car: a different Ubuntu, WiFi chip,
interface name, sensor or ROS version. So this kit keeps the **knowledge** instead: what to set, why, an example that
worked on our cars, and how to check it. Your agent adapts it to your machine.

## Use

Give your agent this repository and say:

> Read `AGENTS.md` and set up this car with the kit. Start with the inventory and ask me before changing things.

Each folder in `skills/` is one topic, with `SKILL.md` (English), `SKILL.ko.md` (Korean) and `examples/`. The
folders are also [Claude Code skills](https://docs.claude.com/en/docs/claude-code/skills): copy one into
`~/.claude/skills/` (or the project's `.claude/skills/`) and the agent loads it when the topic comes up.

| Skill | What you get |
|---|---|
| [car-bringup-overview](skills/car-bringup-overview/SKILL.md) | inventory of the car, order of work, definition of done |
| [usb-devices-udev](skills/usb-devices-udev/SKILL.md) | `/dev/VESC`, `/dev/IMU` that never swap, permissions without `chmod` |
| [wifi-low-latency](skills/wifi-low-latency/SKILL.md) | WiFi power save off (ping max 39 ms → 3 ms), fixed addresses, sensor links |
| [hotspot-fallback](skills/hotspot-fallback/SKILL.md) | known WiFi, else the car's own hotspot: reach it anywhere without a monitor |
| [os-reliability](skills/os-reliability/SKILL.md) | no sleep, performance mode, USB autosuspend off, update policy, logs, SSH |
| [docker-car-container](skills/docker-car-container/SKILL.md) | ROS in a container with serial ports, gamepad and hot-plug |
| [ros2-dds-qos](skills/ros2-dds-qos/SKILL.md) | DDS on the car only, QoS that matches, buffers, domain ids at events |
| [viewer-isolation](skills/viewer-isolation/SKILL.md) | dashboards and viewers that cannot slow or stop the car |
| [gamepad-xbox](skills/gamepad-xbox/SKILL.md) | Xbox wireless pad driver, `joy_node`, deadman buttons |
| [vesc-setup](skills/vesc-setup/SKILL.md) | firmware 6.05, read before write, FOC, servo, timeout, ERPM gain |
| [lidar-imu-setup](skills/lidar-imu-setup/SKILL.md) | lidar network, leveling, IMU axes, mounting TF, scan time stamps |
| [bench-test-safety](skills/bench-test-safety/SKILL.md) | first motion on a stand, measured: delay, rise, timeout, gate |

## Contribute

Found a better setting or a new pitfall? Open a pull request on the skill (both languages if you can) with what you
measured and on which hardware. License: MIT.
