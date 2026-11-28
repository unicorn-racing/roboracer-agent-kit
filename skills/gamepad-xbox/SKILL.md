---
name: gamepad-xbox
description: Get an Xbox wireless gamepad (USB dongle) working for joy_node on the car - xone driver via DKMS, xpad blacklisted, permissions inside Docker, button numbers for deadman/manual/auto, autorepeat. Use when /dev/input/js0 is missing, joy_node publishes nothing, or the deadman buttons do not match.
---

# Xbox wireless gamepad

## Driver

The Xbox Wireless **dongle** (USB `045e:02fe` and similar) needs the out-of-tree `xone` driver (the in-kernel `xpad`
does not support this dongle):

```bash
lsusb | grep -i 045e                      # the dongle
git clone https://github.com/medusalix/xone && cd xone   # what our cars use; follow its README if steps changed
sudo ./install.sh --release && sudo xone-get-firmware.sh  # DKMS module + dongle firmware
echo 'blacklist xpad' | sudo tee /etc/modprobe.d/blacklist-xpad.conf   # xpad grabs the device otherwise (our cars do this)
```

DKMS rebuilds `xone` for each new kernel, but check after every kernel update (`dkms status`): a missing module means
no pad, and no pad means no deadman (`os-reliability`: hold the kernel during the season).

Pairing: press the dongle's button, then hold the pad's small pair button until the logo blinks fast. The pad sleeps
after ~15 min idle; the Xbox button wakes it and it reconnects.

## joy_node

```bash
ls -l /dev/input/js0 /dev/input/by-id/      # appears only while the pad is connected
ros2 run joy joy_node --ros-args -p autorepeat_rate:=20.0
ros2 topic echo /joy
```

- ROS 2 `joy_node` (SDL2) picks up a pad that connects after it started. In Docker it needs `/run/udev` and the
  `input` group (`docker-car-container`); without the group it opens nothing and logs nothing.
- `autorepeat_rate`: republish the last state at this rate even when nothing changes. A deadman gate that checks
  "pad message newer than 0.5 s" needs it, otherwise holding the button still looks like a dead pad.
- Button numbers (ROS 2 `joy_node`, Xbox pad on xone, as on our cars): **A 0, B 1, X 2, Y 3, LB 4, RB 5**.
  Our gate: **LB (4) = manual driving held, RB (5) = autonomous driving held**; release = stop. Axes: left stick
  0/1, LT 2 (1.0 released, -1.0 pressed), right stick 3/4, RT 5, d-pad 6/7. Confirm on your pad: record `/joy` while
  pressing each button once.

## Check

- Pad on: `/dev/input/js0` exists; `ros2 topic hz /joy` ≈ the autorepeat rate.
- Pad off: the gate reports "no pad" and holds the car stopped (`bench-test-safety`).
