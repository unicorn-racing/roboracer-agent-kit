---
name: bench-test-safety
description: First motion of a race car, safely and measured - car on a stand, steering and wheel tests that always end with a stop, speed-step response (delay, rise time, steady error), what happens when commands stop (VESC timeout), and whether the drive gate blocks commands without the deadman. Use before the first drive, after changing the VESC/driver/gate, or after a crash.
---

# Bench tests (wheels off the ground)

## Before anything moves

- The car is on a stand; the driven wheels spin freely; nothing touches them. Tell the user it will move.
- Know the stop: the battery connector within reach, and the drive gate's deadman released.
- Every test command ends with **explicit zeros** (send 0 for ~0.5 s); never rely on "the publisher stopped".
- Start slow (≤ 1 m/s) and short (≤ 2 s).

## Tests ([examples/bench_test.py](examples/bench_test.py), rclpy; set `ERPM_GAIN` to your car's gain)

| Test | Command | Pass |
|---|---|---|
| `steer` | left / center / right (`steering_angle` ±0.15 rad, speed 0, 1 s each) | wheels turn the right way; `/vesc/commands/servo/position` = offset ± gain·angle |
| `step` | 0.5 → 1.0 → 0 m/s, 2 s each, direct to `/vesc/ackermann_cmd` (gate stopped) | speed reaches the target; no oscillation; stops |
| `timeout` | 0.5 m/s, then silence (no zero) | the wheel stops by itself within the VESC timeout |
| `gate` | gate running, deadman released; 0.5 m/s on the gate's input | gate output stays 0; the wheel does not move |

Results on our car (VESC 6.05, 1/10, on a stand): first motion **24-64 ms** after the command, 10-90 % rise
**60-80 ms**, steady error **≤ 0.02 m/s**; a short reverse dip (-0.03 to -0.28 m/s for ~0.1 s) when braking a
free-spinning wheel to 0 (the speed controller overshoots; hidden by load on the ground). Timeout: the wheel stopped
**1.29 s** after the last command with the VESC's default 1000 ms timeout: we recommend ~300 ms (`vesc-setup`).
Gate without deadman: 126 outputs in 2 s, all zero.

## On the ground, after the stand

1. Manual (deadman held, pad): walking speed, straight, then turns. Check `/vesc/odom` speed against reality.
2. Autonomous with a speed cap (e.g. 1-2 m/s) and a person holding the deadman.
3. Raise speed in steps; watch the drive command rate and the gate state in the viewer (`viewer-isolation`).

## Record

Append to `~/CAR_SETUP_LOG.md`: date, firmware, gains, the four results above. The next change compares against them.
