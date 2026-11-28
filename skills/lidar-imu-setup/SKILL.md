---
name: lidar-imu-setup
description: Connect and check the car's lidar (Hokuyo over Ethernet, Livox Mid-360 and its 2D slice) and IMU (MicroStrain, VESC built-in) - addresses, finding an unknown lidar IP, leveling, IMU axis check with gravity, mounting TF, time stamp offsets. Use when a lidar does not publish, the scan looks tilted, SLAM drifts in rotation, or TF/time stamps disagree.
---

# Lidar and IMU

## Hokuyo (UST-10LX/20LX, Ethernet)

- Factory address 192.168.0.10. Give the car's Ethernet port a static 192.168.0.x/24 with no gateway
  (`wifi-low-latency` §5). Driver: `urg_node` with `ip_address: 192.168.0.10`.
- Unknown lidar address: capture on that port (`sudo tcpdump -i <if> -n` or Wireshark) and read the source address.
- RViz: Reliability **Best Effort** for `/scan`.

## Livox Mid-360 (Ethernet, 3D)

- The lidar's address is 192.168.1.1xx (from its serial); the host address and ports are in the driver's
  `MID360_config.json` (`host_net_info`). The host's Ethernet must have that address (e.g. 192.168.1.5/24, or what the
  config says). Driver: Livox-SDK2 + `livox_ros_driver2` (ROS 2: build notes in `docker-car-container`).
- Log "bind failed" = the host address in the config does not exist on this computer (cable out, link down, wrong IP).
- A 2D `/scan` for 2D SLAM/localization: `pointcloud_to_laserscan` on `/livox/lidar` with a thin height band
  (e.g. ±5 cm around the lidar plane), `angle_min/max` for the field you want, `range_min` above the car's own body.
- Time stamps: a Mid-360 frame (10 Hz) is stamped at the **start** of its 100 ms accumulation; a SLAM node that
  compares stamps with arrival reports ~100 ms "late" scans. Decide one correction (e.g. +50 ms, middle of the frame)
  after measuring, and apply it in one place.

## Leveling and mounting TF

- A tilted 2D lidar sees the floor as obstacles and breaks scan matching. RViz: color the scan by **Intensity** with
  "Autocompute bounds" off; floor hits show up as a band. Shim the mount until it is gone.
- `base_link → laser` (and `→ livox_frame`, `→ imu_link`) as static TFs, **measured** (tape and calipers, then refine
  with scan matching). Write in the log which values are measured and which are placeholders; a placeholder TF gives
  maps that bend in turns.
- One-hop static TFs from `base_link` keep every consumer simple.

## IMU axes (check before using any IMU)

With the car level and still:
```bash
ros2 topic echo --once /imu/data | grep -A3 linear_acceleration    # z ≈ +9.8 → z axis up
```
- z ≈ -9.8: the IMU is upside down (or reports in a z-down frame): add a 180° roll/pitch in its TF or the driver's
  rotation setting, or the gyro's yaw rate has the wrong sign.
- Yaw rate sign: turn the car left by hand: `angular_velocity.z` must be positive (ROS REP 103: x forward, y left, z up).
- The VESC's built-in IMU is often rotated ±90° about z: publish the matching TF (example: `base_link→vesc_imu` -90°).
- MicroStrain on Linux: by-id path or `/dev/IMU` (`usb-devices-udev`); driver `microstrain_inertial_driver` with
  `port:` set; 100-200 Hz is plenty.

## Check

- `ros2 topic hz /scan` at the lidar's rate; `ros2 topic hz /imu/data` at the set rate.
- Static car: scan points lie on the walls in RViz (or the viewer's scan-on-map overlay, `viewer-isolation`).
- `ros2 run tf2_ros tf2_echo base_link laser` prints the measured values.
