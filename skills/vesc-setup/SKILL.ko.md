---
name: vesc-setup
description: 1/10 레이스카의 VESC 모터 컨트롤러를 설정하고 확인할 때 쓴다. 펌웨어 선택(6.05), VESC Tool의 read-before-write, FOC detection, 방향, 전류 제한, servo 출력, 내장 IMU, 명령 timeout, ROS 드라이버용 ERPM gain과 servo 보정을 다룬다. VESC를 설치하거나 바꿀 때, 모터가 버벅이거나 반대로 돌 때, 속도와 조향을 보정할 때 쓴다.
---

# VESC

이 일의 대부분은 사람이 **VESC Tool**(GUI, 노트북에서 USB로)에서 한다. 에이전트는 준비하고, 설명하고, ROS에서 확인하고,
값을 차의 config에 적는다. VESC Tool과 ROS 드라이버는 포트를 동시에 쓸 수 없다. 먼저 드라이버를 멈춘다.

## 우리를 살린 규칙

- **Write 전에 Read.** 항상 "Read motor configuration" / "Read app configuration"을 먼저 한다. 읽지 않고 쓰면
  VESC가 VESC Tool의 기본값으로 덮어써질 수 있다.
- 모터 시험은 모두 **바퀴를 땅에서 띄우고** 한다(`bench-test-safety`).
- 차마다 잘 동작하는 설정의 사본을 남긴다(VESC Tool → Backup configuration).

## 펌웨어

우리는 **6.05**를 쓴다(MK6 / MK6 HP용 `VESC_default.bin`). 더 새 릴리스는 우리 구성에서 센서 detection 버그가 있었다.
온라인 archive는 기본으로 최신을 고르니, 6.05를 손으로 고른다. `VESC_default_no_hw_limits.bin`은 쓰지 않는다. 펌웨어를
바꾸면 설정이 초기화될 수 있다. 그러면 아래 단계를 다시 한다. VESC Tool도 6.05로 맞춘다.

## 모터 (FOC)

1. 모터를 구동계에서 뗀다(pinion을 빼거나 바퀴가 자유롭게 돌게 한다).
2. FOC → detect: **R and L → λ (flux linkage) → Apply**, 그다음 **Write motor configuration**. λ가 계속 빨간색이면
   펌웨어가 너무 오래된 것이다.
3. 방향이 반대면 선을 바꾸지 말고 **Invert Motor Direction**(General)을 쓴다(선을 바꾸면 FOC를 다시 해야 한다).
4. 전류 제한: 너무 높으면 gate driver(MK4급 보드의 DRV8301)가 탈 수 있고 출발이 거칠다. 너무 낮으면 무거운 차가
   멈춰 선다. 전압/RPM/advanced 설정은 이유를 모르면 건드리지 않는다.
5. Hall 센서: 자체 encoder protocol을 쓰는 모터는 안 될 수 있다. 레이스에는 sensorless FOC로 충분하다. HFI를 오래 켜 두지
   않는다. 모터가 뜨거워지고, 명령을 계속 보내는 joystick 노드가 있으면 HFI가 계속 켜져 있다.

## Servo와 IMU

- App Settings → General → **Enable Servo Output**. servo PPM 헤더는 JST-PH 3핀, 5 V다. 7.4 V servo를 별도 BEC로
  쓰면 토크가 더 나온다. 그때는 VESC에 신호선만 연결한다.
- 내장 IMU(새 보드): App Settings → General → IMU. 쓰기 전에 ROS에서 축을 확인한다(`lidar-imu-setup`).

## Timeout (안전)

App Settings → General → **Timeout** (ms)와 **Timeout Brake Current**. 명령이 끊기면(드라이버 crash, USB 빠짐)
VESC가 이 시간 뒤에 브레이크를 건다. 우리 차에서 기본값 1000 ms로 재 보니, 0.5 m/s에서 마지막 명령 뒤 **1.29 s**에
바퀴가 멈췄다. **~300 ms**와 몇 A의 brake current로 설정하고, `bench-test-safety`(`timeout` 시험)로 다시 잰다.
app configuration은 먼저 읽은 뒤에 쓴다.

## ROS 드라이버 값

- `port: /dev/VESC` (`usb-devices-udev`).
- `speed_to_erpm_gain` = `60 · pole_pairs · gear_ratio / (2π · wheel_radius)`. gear ratio = spur/pinion × 내부
  감속비다. 예: Traxxas Fiesta + Velineon ≈ 7520, 우리 차 4614. 그다음 확인한다. 스탠드에서 1.0 m/s를 명령하고
  `/vesc/odom`을 회전계와 비교하거나, 땅에서 잰 거리를 달려 본다.
- Servo: `steering_angle_to_servo_gain`과 `..._offset`. servo horn을 기계적으로 가운데에 맞춰 offset이 0.5 근처가
  되게 하고, 그다음 조향 ±0.25 rad 안쪽에서 gain을 보정한다(바퀴 각도나 회전 반경을 잰다).
- `use_servo_cmd_to_calc_angular_velocity: true`이면 odometry가 servo 명령을 기다린다. 누군가 주행 명령을
  publish하기 전까지 `/vesc/odom`이 조용하다(0을 보내는 drive gate만 있어도 된다).

## ROS에서 확인

```bash
ros2 topic echo --once /vesc/sensors/core | grep -E 'voltage_input|fault_code|speed'   # battery V, fault 0
ros2 topic hz /vesc/sensors/core      # ~50 Hz
```
드라이버 log에 "hardware paired"가 있고 "Failed to connect to the VESC"가 없어야 한다. 그다음 `bench-test-safety`.
