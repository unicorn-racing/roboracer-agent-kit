---
name: car-bringup-overview
description: 1/10 자율주행 레이싱카(RoboRacer/F1TENTH)의 컴퓨터를 설정하거나 점검할 때 여기서 시작한다. 기계의 현황(OS, WiFi 칩, USB 장치, 그룹, 기존 설정)을 조사하고, 다른 skill의 순서와 "완료"의 뜻을 알려 준다.
---

# 차 bring-up: 현황 조사와 순서

## 1. 현황 조사 (읽기만 하고, 사용자에게 보여 준다)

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

적어 둘 것: 컴퓨터 모델, Ubuntu와 커널, WiFi 칩(Intel `iwlwifi`, Realtek, MediaTek 등), USB 시리얼 장치마다
`ID_VENDOR_ID:ID_MODEL_ID`와 serial(`udevadm info -q property -n /dev/ttyACM0`), 라이다 종류와 연결 방식(USB,
Ethernet), 게임패드와 그 수신기, ROS를 호스트에서 돌리는지 Docker에서 돌리는지.

## 2. 사용자에게 묻는다

- 차 이름(hostname, 핫스팟 이름, ROS 설정에 쓴다).
- 팀 WiFi(공유기)와, 그 공유기가 주소를 예약할 수 있는지(DHCP reservation).
- 차에 달린 센서, 그리고 그중 메인 배터리로 전원을 받는 것(배터리를 빼면 사라진다).
- 호스트 ROS인지 Docker인지. 우리는 Docker(`docker-car-container`)를 권한다. 호스트가 깨끗하게 남고, 같은 이미지가
  모든 차에서 돈다.
- 이 컴퓨터에서 건드리면 안 되는 다른 것(다른 workspace, conda 환경).

## 3. 순서

`usb-devices-udev` → `wifi-low-latency` → `hotspot-fallback` → `os-reliability` → `docker-car-container` →
`ros2-dds-qos` → `viewer-isolation` → `gamepad-xbox` → `vesc-setup` → `lidar-imu-setup` → `bench-test-safety`.

네트워크를 바꾸면 너 자신의 SSH 연결이 끊길 수 있다. 미리 사용자에게 말하고, 되도록 사용자가 차 옆에 있을 때 한다.

## 4. 완료의 뜻

- [ ] 어떤 순서로 뽑았다 꽂아도 `/dev/VESC`(그리고 `/dev/IMU` 등)가 있다. 어디에도 `sudo chmod`가 없다.
- [ ] 재부팅 뒤에도 WiFi power save가 꺼져 있다. 한가한 네트워크에서 노트북에서 차로 보낸 ping 최대값이 < 10 ms다.
- [ ] 모니터 없이 켜도 차를 쓸 수 있는 상태가 된다. 팀 WiFi에 붙거나, 그 WiFi가 없으면 자체 핫스팟을 연다.
- [ ] 대회 주말 동안 절전, suspend, 자동 커널 업데이트가 없다.
- [ ] 차의 ROS graph가 돌고, 원격 뷰어가 그것을 멈출 수 없다(`viewer-isolation`).
- [ ] 거치대 위 모터 시험(`bench-test-safety`)을 통과했다. 명령이 끊겼을 때 어떻게 되는지도 포함한다.
- [ ] `checks/car-check.sh`(이 차에 맞춘 `CHECK_DEVICES`, `CHECK_CONTAINER`, `CHECK_TOPICS`)에 FAIL이 없다.
      WARN은 고쳤거나 그 이유가 로그에 있다.
- [ ] `~/CAR_SETUP_LOG.md`에 모든 변경과 되돌리는 방법이 적혀 있다.

## 교훈

- **바뀌지 않는 이름이 먼저다.** "어제는 됐는데" 버그의 대부분은 IMU와 VESC가 켜지는 순서가 달라서
  `/dev/ttyACM0`와 `/dev/ttyACM1`이 뒤바뀐 것이었다.
- **배터리가 장치 목록을 바꾼다.** 메인 배터리를 빼면 VESC와 일부 라이다가 사라진다. 이것들을 여는 것은 모두 다시
  시도해야 하고, 시작 과정이 이것들에 의존하면 안 된다.
- **모든 것을 하는 스크립트 하나는 살아남지 못했다.** 인터페이스 이름(`wlo1`, `wlp9s0`, `enx…`), WiFi 칩, 커널,
  배포판이 차마다 달랐다. 단계를 작게 나누고 하나씩 확인한다.
