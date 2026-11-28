---
name: usb-devices-udev
description: Give the car's USB serial devices (VESC, IMU, radio receivers) stable names like /dev/VESC and the right permissions with udev rules, so ttyACM0/ttyACM1 never swap and no one runs sudo chmod. Use when a driver opens the wrong device, gets "permission denied", or a device name changes after a reboot.
---

# USB devices: stable names and permissions

## Why

`/dev/ttyACM0`, `ttyACM1` are numbered in the order devices appear. Power the IMU before the VESC and the numbers swap:
the VESC driver opens the IMU and fails with "device busy", or worse. On our car the stack's default config said
`/dev/ttyACM0` for the VESC, which was the IMU.

## Find the devices

```bash
for d in /dev/ttyACM* /dev/ttyUSB*; do echo "== $d"; udevadm info -q property -n $d | grep -E 'ID_VENDOR_ID|ID_MODEL_ID|ID_SERIAL_SHORT|ID_VENDOR=|ID_MODEL='; done
udevadm info -a -n /dev/ttyACM0 | grep -E 'ATTRS\{(idVendor|idProduct|serial|manufacturer|product)\}' | head
ls -l /dev/serial/by-id/
```

Known ids:

| Device | idVendor:idProduct | Note |
|---|---|---|
| VESC (STM32 virtual COM) | `0483:5740` | **same ids as our MicroStrain IMU** (measured on our car) |
| Lord MicroStrain IMU | `0483:5740` on ours | `manufacturer` = "Lord Microstrain": the only string that differs from the VESC |
| ELRS / CP210x receiver | `10c4:ea60` | any CP210x adapter matches |
| FTDI FT232 | `0403:6001` | set `latency_timer=1` for low latency |
| blink(1) status LED | `27b8:01ed` | USB HID, not serial |

## Rules

Match on what is unique. Vendor:product alone is **not** enough when two devices share it (VESC and MicroStrain): add
`manufacturer` or, best, the `serial`. Template: [examples/99-roboracer.rules](examples/99-roboracer.rules).

```bash
sudo cp examples/99-roboracer.rules /etc/udev/rules.d/   # edit serials/names first
sudo udevadm control --reload-rules && sudo udevadm trigger
```

Permissions: we use `MODE="0666"` on these few devices (simple, works inside Docker with any user). The cleaner way is
`GROUP="dialout", MODE="0660"` and `sudo usermod -aG dialout $USER` (log out and in). Pick one and write it in the log.
Never `sudo chmod 666 /dev/ttyACM0`: it is gone after the next replug.

Then point the drivers at the names: VESC driver `port: /dev/VESC`; MicroStrain `port: /dev/IMU` (or the
`/dev/serial/by-id/...` path, which is stable too and needs no rule).

## Check

```bash
ls -l /dev/VESC /dev/IMU             # both exist and point to different ttyACM*
# unplug both, plug the IMU first, then the VESC (or power the car in the other order): the names follow the device
```

## Pitfalls

- A VESC powered only by the main battery disappears when the battery is out: `/dev/VESC` missing is normal then.
- A rule with only `ATTRS{manufacturer}=="STMicroelectronics"` also matches other STM32 boards (flight controllers,
  IMUs). Add the serial once you know it.
- `ATTRS{serial}` is on the USB device, two levels up from the tty; `udevadm info -a` shows the chain.
- In Docker, the symlink is visible only if `/dev` (or the device) is passed in; see `docker-car-container`.
