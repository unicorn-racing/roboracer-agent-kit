<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./assets/logo-dark.png">
    <img src="./assets/logo-light.png" alt="UNICORN Racing" width="260">
  </picture>
</p>

<h1 align="center">RoboRacer Agent Kit</h1>

<p align="center">
  <b>Let your AI agent set up your RoboRacer car,<br>with the know-how of a team that races.</b>
</p>

<p align="center">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-2ED47A">
  <img alt="ROS 2 Jazzy" src="https://img.shields.io/badge/ROS%202-Jazzy-6E8BFF">
  <img alt="Ubuntu 24.04" src="https://img.shields.io/badge/Ubuntu-24.04-E95420">
  <img alt="15 skills" src="https://img.shields.io/badge/skills-15-FFD166">
  <img alt="English | 한국어" src="https://img.shields.io/badge/docs-English%20%7C%20%ED%95%9C%EA%B5%AD%EC%96%B4-9FB0D6">
</p>

<p align="center">
  <a href="README.ko.md"><b>한국어</b></a> ·
  <a href="#-how-to-use"><b>How to use</b></a> ·
  <a href="#-skills"><b>Skills</b></a> ·
  <a href="#-check-your-car"><b>Check your car</b></a> ·
  <a href="#-measured-what-the-settings-change"><b>Measured</b></a> ·
  <a href="https://hmcl-unist.github.io/unicorn-racing/"><b>Blog</b></a>
</p>

---

We used to hand out **one script that installed everything**. It broke on almost every car: another Ubuntu, another
WiFi chip, another interface name, another sensor. So this kit keeps the **knowledge** instead: what to set, why,
an example that worked on our cars, and how to check it. **Your agent** (Claude Code, Codex, Cursor, ...) reads it
and adapts it to the car in front of it.

<table>
<tr>
<td width="33%" valign="top">

**📚 15 skills**<br>
From USB names and WiFi latency to DDS, QoS, the VESC and the first motion on a stand. One folder each, English and
Korean.

</td>
<td width="33%" valign="top">

**🧪 Tested examples**<br>
udev rules, NetworkManager and driver configs, a hotspot fallback service, CycloneDDS files, a container launcher,
a bench test. All used on our cars.

</td>
<td width="33%" valign="top">

**✅ A read-only checker**<br>
`checks/car-check.sh` tells you, and your agent, what is done and what is missing: PASS / WARN / FAIL per item, with
the skill to read.

</td>
</tr>
</table>

## 🚀 How to use

### 1. Hand it to your agent

Clone the kit on the car (or on the laptop you SSH from), open your agent there, and say:

```text
Read AGENTS.md and set up this car with this kit.
Start with the inventory and checks/car-check.sh, and ask me before you change anything.
```

The agent follows [`AGENTS.md`](AGENTS.md): it inspects first, asks you for what only the team knows (car name, WiFi,
sensors), changes one topic at a time, verifies each step, and keeps a log in `~/CAR_SETUP_LOG.md`.

### 2. Or install the skills

Every folder in [`skills/`](skills) is also a [Claude Code skill](https://docs.claude.com/en/docs/claude-code/skills).
Install them once and the agent loads the right one when the topic comes up ("the VESC is not found", "WiFi is laggy").

```bash
git clone https://github.com/unicorn-racing/roboracer-agent-kit.git
mkdir -p ~/.claude/skills && cp -r roboracer-agent-kit/skills/* ~/.claude/skills/
```

### 3. Check your car

```bash
cd roboracer-agent-kit/checks
./car-check.sh                                                      # host: devices, WiFi, OS, DDS, gamepad
CHECK_DEVICES="/dev/VESC /dev/IMU" CHECK_CONTAINER=car-stack ./car-check.sh   # + the stack container
CHECK_TOPICS="/scan:10 /imu/data:100" CHECK_ROS_EXEC="docker exec car-stack bash -lc" ./car-check.sh   # + topic rates
```

Run it **before** (to see where the car is) and **after** (to prove it is done). No sudo, changes nothing; the exit
code is the number of FAILs.

## ✅ Check your car

What it prints, from one of our cars with the battery out:

```text
== USB devices (usb-devices-udev)
  FAIL  /dev/VESC missing (device unplugged, unpowered, or no udev rule)  → usb-devices-udev
  PASS  /dev/IMU -> /dev/ttyACM0, read/write for racer
== WiFi (wifi-low-latency)
  PASS  power save off now (wlo1)
  PASS  iwlwifi power_save=N
  WARN  a conf.d file still sets powersave = 3 (wins or loses by file order)  → wifi-low-latency §1
== OS (os-reliability)
  WARN  suspend.target is 'static' (not masked)  → os-reliability
  WARN  CPU governor 'powersave', profile balanced  → os-reliability
== Topic rates (bench-test-safety, lidar-imu-setup)
  PASS  /imu/data 200.271 Hz (want ≥ 100)
  FAIL  /scan: no messages  → the skill of that sensor

12 PASS, 11 WARN, 2 FAIL
```

**FAIL** = something the car needs is broken or missing. **WARN** = a recommendation of this kit the car does not
follow yet: fix it, or decide not to and write why in the log.

## 📊 Measured: what the settings change

Some settings make the car **work at all** (stable device names, power-on, the hotspot): `car-check.sh` checks those.
Others change **how well it runs**. Those we measured, with and without:

| Setting | Without | With | Skill |
|---|---|---|---|
| WiFi power save off (NetworkManager + Intel driver) | ping max **39 ms** | **3 ms** | [wifi-low-latency](skills/wifi-low-latency/SKILL.md) |
| WiFi interface power save on → off, our car, ping every 20 ms | p99 **11.4 ms**, max **53 ms** | p99 2.1-2.8 ms, max 2.6-9.2 ms | [wifi-low-latency](skills/wifi-low-latency/SKILL.md) |
| CycloneDDS + loopback config instead of Fast DDS (default), 60 processes | 4.3 cores · 2.9 GB · p99 **85 ms** | 2.1 cores · 1.4 GB · p99 **2.3 ms** | [dds-benchmark](skills/dds-benchmark/SKILL.md) |
| same, 100 processes | 9.3 cores · 6.1 GB · **31 % of links missing** | 5.1 cores · 2.8 GB · **all connected** | [dds-benchmark](skills/dds-benchmark/SKILL.md) |
| CycloneDDS config with `MaxAutoParticipantIndex 200` (60 processes) | **28 of 60 processes fail to start** | all start | [ros2-dds-qos](skills/ros2-dds-qos/SKILL.md) |
| 9 KB scan over a WiFi-like link, 1 % loss: reliable → best effort | p99 **136-242 ms** | p99 **3 ms**, but **7-8 %** of scans lost | [dds-benchmark](skills/dds-benchmark/SKILL.md) |
| CycloneDDS socket buffer `max="10MB"` instead of `min="10MB"` (rmem_max 4 MB) | **no node starts** | works | [ros2-dds-qos](skills/ros2-dds-qos/SKILL.md) |
| 30 ms of work in the controller's node: single-threaded executor → callback groups (C++) | 100 Hz loop p99 **31.6 ms**, **30 % ticks lost** | p99 **1.0 ms**, none lost (Python: still 15.6 ms, GIL) | [control-loop-timing](skills/control-loop-timing/SKILL.md) |
| Busy CPU: normal priority → `SCHED_FIFO` for the control loop | p99 **2.9 ms** | p99 **0.014 ms** | [control-loop-timing](skills/control-loop-timing/SKILL.md) |
| Our NUC under full load, no body shell (heat) | 49 °C | **93 °C in 2 min, 112 throttle events per minute** | [os-reliability](skills/os-reliability/SKILL.md) |

<p align="center">
  <img src="skills/dds-benchmark/results/2026-11-28-ryzen-8cores/dds-scaling.gif" alt="DDS scaling: CPU, memory, latency and connected links from 10 to 100 processes" width="100%">
  <img src="skills/control-loop-timing/results/2026-11-29-ryzen-4cores/loop-timing.png" alt="A 100 Hz control loop: what blocks it and what fixes it" width="100%">
</p>

Re-run them on your own car (Docker only, isolated network):

```bash
cd bench && CPUS=0-7 ./run.sh && ./qos_link.sh && ./loop_timing.sh
sudo skills/wifi-low-latency/test/wifi_ab.sh          # WiFi power save off vs on, ~2 min
skills/os-reliability/test/thermal_log.sh 600         # heat and throttling during a real session
python3 skills/latency-budget/test/stamp_check.py     # age of every stamped topic on the running car
```

## 🧭 Skills

| | Skill | What you get |
|---|---|---|
| 0 | [car-bringup-overview](skills/car-bringup-overview/SKILL.md) | inventory of the car, order of work, definition of done |
| **Hardware & OS** | | |
| 1 | [usb-devices-udev](skills/usb-devices-udev/SKILL.md) | `/dev/VESC`, `/dev/IMU` that never swap; permissions without `chmod` |
| 2 | [os-reliability](skills/os-reliability/SKILL.md) | no sleep, power-on with the battery, full CPU, USB awake, update policy, logs, SSH |
| **Network** | | |
| 3 | [wifi-low-latency](skills/wifi-low-latency/SKILL.md) | WiFi power save off (ping max **39 → 3 ms**), fixed addresses, sensor links |
| 4 | [hotspot-fallback](skills/hotspot-fallback/SKILL.md) | known WiFi, else the car's own hotspot: reach it anywhere, no monitor |
| **ROS & software** | | |
| 5 | [docker-car-container](skills/docker-car-container/SKILL.md) | ROS in a container with serial ports, gamepad and hot-plug |
| 6 | [ros2-dds-qos](skills/ros2-dds-qos/SKILL.md) | DDS on the car only, QoS that matches, buffers, domains at events |
| 7 | [viewer-isolation](skills/viewer-isolation/SKILL.md) | dashboards and viewers that cannot slow or stop the car |
| 📊 | [dds-benchmark](skills/dds-benchmark/SKILL.md) | **measured**: Fast DDS vs CycloneDDS from 10 to 100 processes, QoS over a lossy link |
| ⏱️ | [control-loop-timing](skills/control-loop-timing/SKILL.md) | **measured**: what makes a 100 Hz controller miss ticks, and the fixes |
| ⏱️ | [latency-budget](skills/latency-budget/SKILL.md) | sensor stamps → wheel: measured delays, a stamp checker, the cost of recording |
| **Drive** | | |
| 8 | [gamepad-xbox](skills/gamepad-xbox/SKILL.md) | Xbox wireless pad, `joy_node`, deadman buttons |
| 9 | [vesc-setup](skills/vesc-setup/SKILL.md) | firmware 6.05, read before write, FOC, servo, timeout, ERPM gain |
| 10 | [lidar-imu-setup](skills/lidar-imu-setup/SKILL.md) | lidar network, leveling, IMU axes, mounting TF, time stamps |
| 11 | [bench-test-safety](skills/bench-test-safety/SKILL.md) | first motion on a stand, measured: delay, rise, timeout, gate |

Each skill: **why** → **how** (with examples) → **check** → **pitfalls**.

## 🏎️ Tested on

| | |
|---|---|
| Computer | Intel NUC (Core Ultra 7), Ubuntu 24.04, kernel 7.0 |
| ROS | ROS 2 Jazzy in Docker, CycloneDDS |
| Drive | VESC (firmware 6.05), Xbox wireless pad (xone) |
| Sensors | Livox Mid-360, Hokuyo UST, Lord MicroStrain IMU, VESC IMU |
| Network | Intel AX211 WiFi, team router + the car's own hotspot |

Other hardware works the same way; the skills say what to change. Tell us what you tested.

## 🤝 Contributing

Found a better setting, a new pitfall, or another computer (Jetson, other mini PCs)? Open a pull request on the skill,
with what you measured and on which hardware. English and Korean if you can; one language is fine too.

## 📄 License

[MIT](LICENSE) © UNICORN Racing (HMCLab, UNIST). Made by the team behind the
[UNICORN Racing blog](https://hmcl-unist.github.io/unicorn-racing/).
