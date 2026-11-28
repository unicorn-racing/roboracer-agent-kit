---
name: docker-car-container
description: 차의 ROS 2 스택을 Docker 컨테이너에서 돌리되 serial 장치, 게임패드, 나중에 꽂는 장치(배터리 교체)까지 보이게 하고, host 네트워크, 부팅 시 재시작, --privileged 없이 한다. 차를 host에 깐 ROS나 conda에서 Docker로 옮길 때, 또는 컨테이너가 /dev/VESC, /dev/input/js0을 열지 못하거나 배터리를 바꾼 뒤 장치를 잃을 때 쓴다.
---

# 컨테이너 안의 차 ROS

## 왜 컨테이너인가

host는 평범한 Ubuntu로 둔다(네트워크, udev, Docker). ROS, 드라이버, 스택은 이미지 하나에 담는다. 모든 차와
노트북에서 같고, 한 번 빌드해서 고정한다. 노트북에서 더 이상 ROS가 필요 없게 되자 우리는 host conda 환경
(RoboStack)을 버렸다.

## 장치: `--device`가 아니라 /dev를 bind하고 class로 허용한다

`--device /dev/ttyACM1`은 컨테이너가 시작될 때 정해진다. 배터리를 뽑으면 VESC가 다시 enumerate되고, 컨테이너에는
죽은 파일이 남는다. 대신 `/dev` 전체를 bind하고 cgroup에서 장치 **class**를 허용한다.

| Class | Major | 용도 |
|---|---|---|
| USB CDC serial `ttyACM*` | 166 | VESC, MicroStrain |
| USB serial `ttyUSB*` | 188 | FTDI / CP210x 어댑터 |
| input `js*`, `event*` | 13 | 게임패드 (`joy_node`) |
| raw USB `bus/usb` | 189 | HID 장치 (blink(1)), libusb 장치 |

```bash
# /run/udev: joy_node (SDL) and other libudev users then see devices plugged in later
docker run ... -v /dev:/dev \
  --device-cgroup-rule='c 166:* rmw' --device-cgroup-rule='c 188:* rmw' --device-cgroup-rule='c 13:* rmw' \
  -v /run/udev:/run/udev:ro \
  --group-add $(getent group input | cut -d: -f3) --group-add $(getent group dialout | cut -d: -f3) \
  --user $(id -u):$(id -g) ...
```

`--group-add` 줄이 중요하다. `/dev/input/js0`은 `root:input 0660`이다. 우리 컨테이너는 게임패드를 보기는 했지만,
컨테이너 사용자가 host의 `input` group에 들기 전까지 `joy_node`는 아무것도 publish하지 않았다(group **번호**는
host의 것을 쓴다).

## 네트워크와 수명

- `--network host --ipc host`: DDS discovery와 shared memory가 host에서처럼 된다. 차의 포트는 host의 포트다.
- `--restart unless-stopped` + `--init`: 재부팅이나 crash 뒤에 다시 뜬다. `docker stop`으로 멈추면 멈춘 채로 있다.
- `--privileged`는 쓰지 않는다. 빠진 권한을 가려 버려서, 정작 어느 권한이 빠졌는지 알아야 하는 날에 모르게 된다.

전체 예제: [examples/run-car-container.sh](examples/run-car-container.sh).

## 이미지

- ROS 2 base에서 `FROM`(`ros:jazzy-ros-base` 또는 직접 만든 빌드 이미지), 패키지가 있으면
  `apt-get install ros-jazzy-<driver>`(urg_node, microstrain_inertial_driver, joy, pointcloud_to_laserscan, ...).
- 소스로 빌드하는 드라이버(Livox SDK2 + livox_ros_driver2, VESC): **commit을 고정**하고(`git checkout <sha>`)
  버전을 이미지 안 파일에 적어 둔다. 고정하지 않은 `master` 때문에 시즌 중간에 빌드가 깨진 적이 있다.
- Jazzy에서 Livox ROS 2 드라이버: `package_ROS2.xml`을 `package.xml`로 복사하고
  `-DROS_EDITION=ROS2 -DDISTRO_ROS=jazzy`로 빌드한다(`DISTRO_ROS`가 없으면 CMake가 NOTFOUND 변수로 실패한다).
- 스택 소스는 mount한 폴더(빠르게 고치기)로 둬도 되고 `COPY`(고정된 release)로 넣어도 된다. 둘 다 된다.

## 확인

```bash
docker exec <c> ls -l /dev/VESC /dev/IMU /dev/input/js0      # visible
docker exec <c> id                                           # includes the input and dialout gids
# pull and reinsert the battery / replug the pad: the node reconnects without restarting the container
docker inspect -f '{{.HostConfig.RestartPolicy.Name}} {{.HostConfig.DeviceCgroupRules}}' <c>
```
