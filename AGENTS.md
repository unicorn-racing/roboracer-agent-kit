# Instructions for the agent setting up a RoboRacer car

You are helping a team set up a 1/10 autonomous race car (RoboRacer, formerly F1TENTH): a small computer
(Intel NUC, Jetson, mini PC) on a car with a VESC motor controller, an IMU, a lidar and a gamepad.
This kit is **not** an install script. It is the experience of UNICORN Racing (HMCLab, UNIST): what to set, why,
example files that worked on our cars, and how to check each step. Every car is different (computer, Ubuntu
version, WiFi chip, sensors, ROS distribution), so you adapt the examples to the machine in front of you.

## How to work

**Measure first and last:** run `checks/car-check.sh` (read-only, no sudo) before you change anything and again at
the end. Show both outputs to the user and keep them in `~/CAR_SETUP_LOG.md`. Every FAIL must be fixed; every WARN is
either fixed or explained in the log.

1. **Look before you change.** Start with `skills/car-bringup-overview`: take the inventory it lists (OS, kernel,
   WiFi chip, USB devices, groups, what is already configured) and show it to the user before changing anything.
2. **Ask for what only the team knows**: the car's name, the team's WiFi, which sensors are mounted, the lidar's
   address, whether the computer runs anything else, whether ROS runs on the host or in Docker.
3. **One topic at a time, verified.** Each skill ends with a *Check* section. Do not move on until it passes. Prefer
   small files in `/etc/*/conf.d`, `/etc/udev/rules.d`, `/etc/sysctl.d` over editing big shared files.
4. **Keep a log on the car**: append what you changed, where, and how to undo it to `~/CAR_SETUP_LOG.md`.
   The next person (or agent) reads it first.
5. **Never write secrets into a repository or a log**: WiFi passwords, tokens, SSH keys. Keep them in root-only files
   on the car (`chmod 600`) and tell the user where they are.
6. **Hardware safety comes first.** Before anything that can move the motor or the steering: wheels off the ground
   (car on a stand), and the user knows it will move. See `skills/bench-test-safety`.
7. **Do not run a whole example file blindly.** Read it, change what is machine-specific (interface names, ids,
   addresses, paths), then apply it.
8. **Ask before** rebooting, changing the network the user is connected through (you may lose the connection),
   changing VESC firmware or motor settings, deleting anything, or touching another project's environment.

## Order

| # | Skill | Why |
|---|---|---|
| 0 | `car-bringup-overview` | inventory, order, what "done" means |
| 1 | `usb-devices-udev` | `/dev/VESC`, `/dev/IMU`: stable names and permissions |
| 2 | `wifi-low-latency` | WiFi power save off (the biggest latency win), fixed addresses |
| 3 | `hotspot-fallback` | the car joins a known WiFi or opens its own hotspot: no monitor, no keyboard |
| 4 | `os-reliability` | no sleep, no surprise updates, performance mode, power-on after power loss |
| 5 | `docker-car-container` | the car's ROS in a container with the devices it needs |
| 6 | `ros2-dds-qos` | DDS on the car only, QoS that matches, buffer sizes |
| 7 | `viewer-isolation` | remote viewers and dashboards that cannot disturb the car |
| 8 | `gamepad-xbox` | the pad, its driver, the deadman button |
| 9 | `vesc-setup` | firmware, FOC, servo, timeout, ERPM gain |
| 10 | `lidar-imu-setup` | lidar network, IMU axes, mounting TF, time stamps |
| 11 | `bench-test-safety` | first motion on a stand, measured |
| 12 | `dds-benchmark` | measure Fast DDS vs CycloneDDS and QoS on this computer before choosing |
| 13 | `control-loop-timing` | keep the controller on time: executors, callback groups, real-time priority |
| 14 | `latency-budget` | measure stamps and delays from sensor to wheel |

Skip what does not apply (no Docker, no gamepad, ...), but say so in the log.

## Where these come from

UNICORN Racing's blog posts (VESC, wiring, WiFi latency, lidar) and our cars. The proven reference implementation
(car image, Control Board, Pitwall viewer) is in UNICORN Racing's racestack repository; ask the team for access if
you need it. Every value in the examples was measured or used on a real car, and the skills say which ones you must
change.
