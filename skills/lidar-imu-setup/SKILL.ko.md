---
name: lidar-imu-setup
description: 차의 라이다(Ethernet Hokuyo, Livox Mid-360과 그 2D 단면)와 IMU(MicroStrain, VESC 내장)를 연결하고 확인할 때 쓴다. 주소, 모르는 라이다 IP 찾기, 수평 맞추기, 중력으로 IMU 축 확인, 장착 TF, time stamp offset을 다룬다. 라이다가 publish하지 않거나, scan이 기울어 보이거나, SLAM이 회전으로 drift하거나, TF/time stamp가 안 맞을 때 쓴다.
---

# 라이다와 IMU

## Hokuyo (UST-10LX/20LX, Ethernet)

- 공장 주소는 192.168.0.10이다. 차의 Ethernet 포트에 gateway 없이 고정 192.168.0.x/24를 준다
  (`wifi-low-latency` §5). 드라이버: `urg_node`에 `ip_address: 192.168.0.10`.
- 라이다 주소를 모르면 그 포트에서 패킷을 잡아(`sudo tcpdump -i <if> -n`이나 Wireshark) source 주소를 읽는다.
- RViz: `/scan`의 Reliability를 **Best Effort**로 한다.

## Livox Mid-360 (Ethernet, 3D)

- 라이다 주소는 192.168.1.1xx다(serial에서 나온다). host 주소와 포트는 드라이버의 `MID360_config.json`
  (`host_net_info`)에 있다. host의 Ethernet에 그 주소가 있어야 한다(예: 192.168.1.5/24, 또는 config에 적힌 것).
  드라이버: Livox-SDK2 + `livox_ros_driver2`(ROS 2 빌드 메모는 `docker-car-container`에 있다).
- log의 "bind failed"는 config의 host 주소가 이 컴퓨터에 없다는 뜻이다(케이블 빠짐, link down, 틀린 IP).
- 2D SLAM/localization용 2D `/scan`: `/livox/lidar`에 `pointcloud_to_laserscan`을 얇은 높이 띠로 건다
  (예: 라이다 평면 기준 ±5 cm). `angle_min/max`는 원하는 시야로, `range_min`은 차 자신의 몸체보다 크게 한다.
- Time stamp: Mid-360 프레임(10 Hz)은 100 ms 누적의 **시작** 시각으로 찍힌다. stamp를 도착 시각과 비교하는 SLAM
  노드는 scan이 ~100 ms "늦다"고 알린다. 재 본 뒤에 보정 하나를 정하고(예: +50 ms, 프레임 가운데), 한 곳에서만 적용한다.

## 수평 맞추기와 장착 TF

- 2D 라이다가 기울면 바닥을 장애물로 보고 scan matching이 깨진다. RViz에서 scan을 **Intensity**로 색칠하고
  "Autocompute bounds"를 끈다. 바닥에 맞은 점이 띠로 보인다. 띠가 없어질 때까지 마운트에 shim을 넣는다.
- `base_link → laser`(그리고 `→ livox_frame`, `→ imu_link`)는 static TF로 두고, **잰 값**을 쓴다(줄자와 캘리퍼로
  재고, scan matching으로 다듬는다). 어떤 값이 잰 것이고 어떤 값이 임시값인지 log에 적는다. 임시 TF는 회전 구간에서
  휘는 지도를 만든다.
- `base_link`에서 한 단계로 가는 static TF로 두면 쓰는 쪽이 모두 단순해진다.

## IMU 축 (어떤 IMU든 쓰기 전에 확인)

차를 수평으로 두고 가만히 둔 채:
```bash
ros2 topic echo --once /imu/data | grep -A3 linear_acceleration    # z ≈ +9.8 → z axis up
```
- z ≈ -9.8: IMU가 뒤집혀 있다(또는 z-down frame으로 보낸다). TF나 드라이버의 rotation 설정에 180° roll/pitch를
  더한다. 안 그러면 gyro의 yaw rate 부호가 틀린다.
- Yaw rate 부호: 차를 손으로 왼쪽으로 돌린다. `angular_velocity.z`가 양수여야 한다(ROS REP 103: x 앞, y 왼쪽, z 위).
- VESC 내장 IMU는 z축으로 ±90° 돌아가 있는 경우가 많다. 그에 맞는 TF를 publish한다(예: `base_link→vesc_imu` -90°).
- Linux의 MicroStrain: by-id 경로나 `/dev/IMU`(`usb-devices-udev`). 드라이버 `microstrain_inertial_driver`에
  `port:`를 설정한다. 100-200 Hz면 충분하다.

## 확인

- `ros2 topic hz /scan`이 라이다 주기, `ros2 topic hz /imu/data`가 설정한 주기다.
- 차가 멈춘 상태에서 RViz(또는 뷰어의 scan-on-map overlay, `viewer-isolation`)에서 scan 점이 벽 위에 놓인다.
- `ros2 run tf2_ros tf2_echo base_link laser`가 잰 값을 출력한다.
