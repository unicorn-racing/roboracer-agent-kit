---
name: vesc-setup
description: Set up and check a VESC motor controller for a 1/10 race car - firmware choice (6.05), VESC Tool read-before-write, FOC detection, direction, current limits, servo output, built-in IMU, the command timeout, ERPM gain and servo calibration for the ROS driver. Use when installing or replacing a VESC, when the motor stutters or spins the wrong way, or when calibrating speed and steering.
---

# VESC

Most of this is done in **VESC Tool** (GUI, on a laptop over USB) by a person; the agent prepares, explains, checks
from ROS, and writes the values into the car's config. VESC Tool and the ROS driver cannot use the port at the same
time: stop the driver first.

## Rules that saved us

- **Read before Write.** Always "Read motor configuration" / "Read app configuration" first. Writing without reading
  can overwrite the VESC with VESC Tool's defaults.
- **Wheels off the ground** for every motor test (`bench-test-safety`).
- Keep a copy of the working configuration (VESC Tool → Backup configuration) for each car.

## Firmware

We use **6.05** (`VESC_default.bin` for MK6 / MK6 HP); newer releases had sensor-detection bugs on our setup. The
online archive defaults to the newest: pick 6.05 by hand. Do not use `VESC_default_no_hw_limits.bin`. Settings can
reset after a firmware change: redo the steps below. VESC Tool 6.05 matches.

## Motor (FOC)

1. Motor detached from the drivetrain (pinion off or wheels free).
2. FOC → detect: **R and L → λ (flux linkage) → Apply**, then **Write motor configuration**. If λ stays red, the
   firmware is too old.
3. Wrong direction: use **Invert Motor Direction** (General), not swapped wires (that needs FOC again).
4. Current limits: too high can burn the gate driver (DRV8301 on MK4-class boards) and gives harsh starts; too low
   stalls a heavy car. Leave voltage/RPM/advanced settings alone unless you know why.
5. Hall sensors: motors with their own encoder protocol may not work; sensorless FOC is fine for racing. Do not leave
   HFI on for long: the motor heats up, and a joystick node that keeps sending commands keeps HFI active.

## Servo and IMU

- App Settings → General → **Enable Servo Output**. The servo PPM header is JST-PH 3-pin, 5 V. A 7.4 V servo on a
  separate BEC gives more torque: then connect only the signal wire to the VESC.
- Built-in IMU (newer boards): App Settings → General → IMU. Check its axes in ROS before using it (`lidar-imu-setup`).

## Timeout (safety)

App Settings → General → **Timeout** (ms) and **Timeout Brake Current**. If commands stop (driver crash, USB unplug),
the VESC brakes after this time. Measured on our car with the default 1000 ms: the wheel stopped **1.29 s** after the
last command at 0.5 m/s. Set **~300 ms** and a brake current of a few A, then measure again with
`bench-test-safety` (`timeout` test). Write app configuration after reading it first.

## ROS driver values

- `port: /dev/VESC` (`usb-devices-udev`).
- `speed_to_erpm_gain` = `60 · pole_pairs · gear_ratio / (2π · wheel_radius)`; gear ratio = spur/pinion × internal
  ratio. Example: Traxxas Fiesta + Velineon ≈ 7520; our car 4614. Then check: command 1.0 m/s on the stand, compare
  `/vesc/odom` with a tachometer, or drive a measured distance on the ground.
- Servo: `steering_angle_to_servo_gain` and `..._offset`. Center the servo horn mechanically so the offset is near 0.5,
  then calibrate gain within about ±0.25 rad of steering (measure the wheel angle or the turning radius).
- `use_servo_cmd_to_calc_angular_velocity: true` makes the odometry wait for servo commands: `/vesc/odom` is silent
  until something publishes drive commands (a drive gate that sends zeros is enough).

## Check from ROS

```bash
ros2 topic echo --once /vesc/sensors/core | grep -E 'voltage_input|fault_code|speed'   # battery V, fault 0
ros2 topic hz /vesc/sensors/core      # ~50 Hz
```
Driver log "hardware paired" / no "Failed to connect to the VESC". Then `bench-test-safety`.
