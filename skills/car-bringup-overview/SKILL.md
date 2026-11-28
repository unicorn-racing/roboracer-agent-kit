---
name: car-bringup-overview
description: Start here when setting up or auditing the computer of a 1/10 autonomous race car (RoboRacer/F1TENTH). Takes an inventory of the machine (OS, WiFi chip, USB devices, groups, existing config), gives the order of the other skills and what "done" means.
---

# Car bring-up: inventory and order

## 1. Inventory (read only, show it to the user)

```bash
cat /etc/os-release | head -3; uname -r; nproc; free -g | head -2
lspci | grep -iE 'net|wireless'; lsusb                        # WiFi chip, USB devices (VESC, IMU, dongles)
ls -l /dev/ttyACM* /dev/ttyUSB* /dev/serial/by-id/ 2>&1        # serial devices and their stable ids
ls /etc/udev/rules.d/ /etc/NetworkManager/conf.d/ /etc/modprobe.d/ /etc/sysctl.d/ 2>&1
id                                                             # groups: dialout? input? docker?
nmcli -t -f NAME,TYPE,AUTOCONNECT,AUTOCONNECT-PRIORITY connection show
ip -br addr; ip route
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
systemctl is-enabled sleep.target suspend.target unattended-upgrades docker ssh 2>&1
timedatectl | grep -E 'zone|synchronized'
ls /opt/ros 2>&1; docker --version 2>&1; ls ~                  # ROS on the host? Docker? earlier workspaces
cat ~/CAR_SETUP_LOG.md 2>/dev/null | tail -30                  # what was done before
```

Write down: computer model, Ubuntu and kernel, WiFi chip (Intel `iwlwifi`, Realtek, MediaTek...), each USB serial
device with its `ID_VENDOR_ID:ID_MODEL_ID` and serial (`udevadm info -q property -n /dev/ttyACM0`), the lidar type and
how it connects (USB, Ethernet), the gamepad and its receiver, and whether ROS runs on the host or in Docker.

## 2. Ask the user

- Car name (used for the hostname, the hotspot name and the ROS config).
- The team WiFi (router) and whether it can reserve addresses (DHCP reservation).
- Which sensors are on the car, and which are powered by the main battery (they disappear when it is out).
- Host ROS or Docker. We recommend Docker (`docker-car-container`): the host stays clean and the same image runs on
  every car.
- Anything else on this computer that must not be disturbed (other workspaces, conda environments).

## 3. Order

`usb-devices-udev` → `wifi-low-latency` → `hotspot-fallback` → `os-reliability` → `docker-car-container` →
`ros2-dds-qos` → `viewer-isolation` → `gamepad-xbox` → `vesc-setup` → `lidar-imu-setup` → `bench-test-safety`.

Network changes can cut your own SSH session: tell the user before, and prefer doing them with the user next to the car.

## 4. Done means

- [ ] `/dev/VESC` (and `/dev/IMU`, ...) exist after unplugging and replugging in any order; no `sudo chmod` anywhere.
- [ ] WiFi power save is off after a reboot; ping max from the laptop to the car < 10 ms on an idle network.
- [ ] The car boots to a usable state with no monitor: on the team WiFi, or on its own hotspot when that WiFi is absent.
- [ ] No sleep, no suspend, no automatic kernel update during a race weekend.
- [ ] The car's ROS graph runs, and the remote viewer cannot stop it (`viewer-isolation`).
- [ ] The motor test on a stand passed (`bench-test-safety`), including what happens when commands stop.
- [ ] `checks/car-check.sh` (with `CHECK_DEVICES`, `CHECK_CONTAINER`, `CHECK_TOPICS` for this car) shows no FAIL;
      every WARN is fixed or explained in the log.
- [ ] `~/CAR_SETUP_LOG.md` lists every change and how to undo it.

## Lessons

- **Stable names first.** Most "it worked yesterday" bugs were `/dev/ttyACM0` and `/dev/ttyACM1` swapping because the
  IMU and the VESC powered up in a different order.
- **The battery changes the device list.** VESC and some lidars vanish when the main battery is out; anything that
  opens them must retry, and the startup must not depend on them.
- **One script for everything did not survive.** Interface names (`wlo1`, `wlp9s0`, `enx…`), WiFi chips, kernels and
  distros differed on every car. Keep the steps small and checked.
