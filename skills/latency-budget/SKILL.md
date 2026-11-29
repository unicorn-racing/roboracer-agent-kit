---
name: latency-budget
description: Know how old the car's information is when it acts - sensor time stamps, driver and transport delay, localization and control computation, actuation delay, and what recording a bag adds - with a read-only checker for every stamped topic and the numbers we measured. Use when the car oscillates or cuts corners at speed, when localization looks shifted, or before tuning a controller's delay compensation.
---

# Latency budget: from the sensor to the wheel

At 6 m/s, every 50 ms of delay is 0.3 m driven on old information. Delay hides in several places, and some of it is
in the **time stamps**: a scan stamped 28 ms late looks, to localization, like a car 28 ms further back.

## The chain, with what we measured

| Stage | What to measure | Measured on our cars |
|---|---|---|
| Sensor stamp vs reality | the stamp convention of the driver | Hokuyo: header stamps **28.18 ms late**; uncorrected, localization median error doubled to 0.077 m (racestack `docs/slam/REAL_CAR.md`) |
| | | Livox Mid-360 2D slice: stamped at the **start** of its 100 ms frame, SLAM sees each scan **~102 ms** old |
| Driver → node (age at arrival) | `stamp_check.py`: receive time − stamp | MicroStrain IMU 200 Hz: **1.0 ms** p50, 8.2 ms p99; interval p99 = 2.4 × mean (USB) |
| DDS transport on the car | `dds-benchmark` | 29-50 µs p50 with CycloneDDS loopback, up to 85 ms p99 with Fast DDS at 60 processes |
| Localization / planning / control compute | the stack's own latency topics, `control-loop-timing` | SLAM graph inline in the scan callback: 0.5-1.4 s; on a worker thread: ≤ 10 ms |
| Command → wheel (VESC) | `bench-test-safety` step test | first motion **24-64 ms**, 10-90 % rise **60-80 ms** |
| Whole loop, identified from driving | delay identification on logs | **40-80 ms** actuation delay (live stack); completion 60/60 → 50/60 laps with +60 ms delay (racestack `docs/next/RESULTS.md`) |

## Measure the stamps on your car (read-only)

```bash
python3 test/stamp_check.py                    # every topic with a header, 10 s
python3 test/stamp_check.py /scan /imu/data --seconds 30
```

It prints rate, interval jitter (p99 / mean) and **age at arrival** (p50 / p99). Read it like this:

- age ≈ one sensor period or more (e.g. ~100 ms for a 10 Hz lidar): the stamp is the start of the frame. Decide where
  the true measurement time is (middle of the frame?) and correct it **once**, in the driver or the first consumer.
- age that drifts over minutes: the sensor has its own clock (Livox without PTP stamps time since power-on). Sync it
  (PTP / `ptp4l` for the Mid-360) or restamp on arrival.
- `stamp 0 (not set)`: the publisher never sets the stamp (our SLAM's `/map` does this); harmless for a map, wrong for
  anything that is fused in time.
- interval p99 ≫ mean: bursty driver or USB; fine for an IMU at 200 Hz, a problem for a 40 Hz scan.

Ages are only meaningful on the same computer (or with synced clocks): run it on the car.

## Recording a bag costs something

`ros2 bag record` subscribes to everything and writes to disk on the same CPU and DDS.

- In racestack's full SLAM stack (simulation): with the recorder on `/scan` + 15 topics, **230-270 scans per run arrived
  more than 50 ms late, p99 80-113 ms**; without it, none late (racestack `docs/slam/RESULTS.md` §8.11).
- In our synthetic car-like graph (`bench/record_cost.sh`, 4 cores, 5 MB/s of point clouds, CycloneDDS loopback):
  recording everything raised the `/scan` p99 from 0.2 to 0.6 ms, no loss, recorder 0.03 cores
  ([results](results/2026-11-29/record-cost.jsonl)). A light graph on a fast PC hides most of the cost: measure on
  your own stack, recorder on and off, with its scan-lag metric.
- Record what you need (`--exclude-topics /livox/lidar` when you do not need the cloud), MCAP storage, best-effort
  QoS override for sensor topics, and stop the recorder with Ctrl-C (SIGINT) so the file is closed properly.
  (The synthetic messages are mostly zeros, so their compressed size says nothing about real data.)

## Check

Every input of the controller has an age at arrival below one period of the controller, or a known, corrected offset;
the car's delay compensation uses the measured command → wheel delay, not a guess.
