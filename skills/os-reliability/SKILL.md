---
name: os-reliability
description: Make the car's Ubuntu computer behave like an appliance - never sleeps, powers on with the battery, runs at full CPU speed, keeps USB devices awake, does not update its kernel during an event, caps log sizes, keys-only SSH, synced time. Use when setting up a car or after "it stopped responding", "it rebooted itself", "the disk filled up", "the driver vanished after an update".
---

# The OS as an appliance

Each item: what, why, how, check. Apply what fits; log every change in `~/CAR_SETUP_LOG.md`.

## Power on with the battery (BIOS)

NUCs: BIOS → Power → **After Power Failure: Power On**. Plugging the battery then boots the car; no button presses
on a car in a race. Cannot be checked from Linux: ask the user to confirm.

## Never sleep

```bash
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
```
The desktop's "never sleep" covers only one user session; masking covers everything. Check: `systemctl is-enabled suspend.target` → `masked`.

## Full CPU speed while racing

```bash
powerprofilesctl set performance              # Ubuntu with power-profiles-daemon (persists)
cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor | sort | uniq -c
```
Without the daemon: `cpupower frequency-set -g performance` (package `linux-tools-common`) in a systemd unit. A
`powersave` governor adds latency jitter to control loops. Some teams also pin control nodes to cores and use
`chrt -f` (real-time priority); only do that with measurements, the core layout differs per CPU.

## USB devices stay awake

Linux suspends idle USB devices after 2 s (`/sys/module/usbcore/parameters/autosuspend`). A sleeping USB-Ethernet
adapter or serial device adds wake-up delay or drops. Either globally, kernel command line `usbcore.autosuspend=-1`
(`/etc/default/grub` → `GRUB_CMDLINE_LINUX_DEFAULT`, `sudo update-grub`, reboot), or per device with udev
(`ATTR{power/control}="on"`, see `usb-devices-udev/examples/99-roboracer.rules`).
Check: `cat /sys/bus/usb/devices/*/power/control | sort | uniq -c` (all `on`).

## No surprise updates

Unattended upgrades can install a new kernel; at the next boot out-of-tree drivers (the Xbox pad's `xone` via DKMS,
some WiFi drivers) may be missing. Before an event:
```bash
sudo apt-mark hold linux-image-generic linux-headers-generic   # or disable unattended-upgrades on race cars
dkms status                                                   # after any kernel update: every module "installed" for the new kernel
```
Update deliberately, at home, then test the pad, WiFi and sensors.

## Logs that cannot fill the disk

`/etc/docker/daemon.json` ([example](examples/daemon.json)): `"log-driver": "json-file", "log-opts": {"max-size": "20m", "max-file": "3"}`
(restart docker; applies to new containers). journald: `SystemMaxUse=500M` in `/etc/systemd/journald.conf.d/size.conf`.
Rosbags and maps: a separate folder, cleaned by the team.

## SSH

Keys only, once your key works: `ssh-copy-id user@car`, then `PasswordAuthentication no` in
`/etc/ssh/sshd_config.d/10-keys-only.conf`, `sudo systemctl reload ssh`. Never put passwords in aliases
(`sshpass -p ...`) or in repos. Keep one way in when you change this (a second open session).

## Time

`timedatectl` should say `System clock synchronized: yes`. Several computers that share sensor data (car + laptop
logging) need the same clock: use `chrony`, with the car as server on its hotspot if there is no internet. ROS time
stamps from two unsynchronized machines make TF and message filters fail.

## Desktop

`WaylandEnable=false` in `/etc/gdm3/custom.conf` helps remote GUI tools on some NUCs. Headless cars can boot to
`multi-user.target` (`sudo systemctl set-default multi-user.target`) to save memory and CPU.

## Heat (measured on our car)

A NUC inside a car body runs hot, and a hot CPU slows down: the controller and SLAM then get less CPU exactly when
the car is working hardest. Our car (Core Ultra 7, on a stand, **no body shell**), all cores loaded:
**49 → 93 °C in 2 minutes, still rising**; clock 3.3 → 3.1 GHz; **112 thermal-throttle events in one minute**
(the counter showed ~149 000 since boot). In the shell and over a 10-minute race it will be worse.

```bash
./test/thermal_log.sh 600          # during a real session, in the body shell: clock, temperature, throttle events
LOAD=1 ./test/thermal_log.sh 120   # bench test with every core loaded (ends by itself)
```

Fixes: an air path through the body (inlet and outlet near the NUC fan), the BIOS fan profile set to performance,
no unnecessary load on the car (build and record elsewhere). The `performance` CPU profile makes it hotter: use it
together with cooling, and check with `thermal_log.sh`. `car-check.sh` warns when throttling happened since boot.

## Check list

```bash
systemctl is-enabled suspend.target                 # masked
powerprofilesctl get                                # performance
cat /sys/module/usbcore/parameters/autosuspend      # -1 (or per-device "on")
apt-mark showhold                                   # kernel held during the season (if chosen)
docker info | grep -i 'logging driver'; cat /etc/docker/daemon.json
grep -r PasswordAuthentication /etc/ssh/sshd_config.d/
timedatectl | grep synchronized
```
