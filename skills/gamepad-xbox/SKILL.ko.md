---
name: gamepad-xbox
description: 차에서 joy_node가 Xbox 무선 게임패드(USB 동글)를 쓰게 할 때 쓴다. DKMS로 xone 드라이버 설치, xpad blacklist, Docker 안 권한, deadman/manual/auto 버튼 번호, autorepeat를 다룬다. /dev/input/js0가 없거나, joy_node가 아무것도 publish하지 않거나, deadman 버튼이 맞지 않을 때 쓴다.
---

# Xbox 무선 게임패드

## 드라이버

Xbox Wireless **동글**(USB `045e:02fe` 등)은 커널 밖 `xone` 드라이버가 있어야 한다(커널에 든 `xpad`는 이 동글을
지원하지 않는다).

```bash
lsusb | grep -i 045e                      # the dongle
git clone https://github.com/medusalix/xone && cd xone   # what our cars use; follow its README if steps changed
sudo ./install.sh --release && sudo xone-get-firmware.sh  # DKMS module + dongle firmware
echo 'blacklist xpad' | sudo tee /etc/modprobe.d/blacklist-xpad.conf   # xpad grabs the device otherwise (our cars do this)
```

DKMS가 새 커널마다 `xone`을 다시 빌드하지만, 커널을 올릴 때마다 확인한다(`dkms status`). 모듈이 없으면 패드가 없고,
패드가 없으면 deadman도 없다(`os-reliability`: 시즌 중에는 커널을 고정한다).

페어링: 동글의 버튼을 누르고, 패드의 작은 pair 버튼을 로고가 빠르게 깜빡일 때까지 누르고 있는다. 패드는 ~15분 동안
안 쓰면 잠든다. Xbox 버튼을 누르면 깨어나서 다시 연결된다.

## joy_node

```bash
ls -l /dev/input/js0 /dev/input/by-id/      # appears only while the pad is connected
ros2 run joy joy_node --ros-args -p autorepeat_rate:=20.0
ros2 topic echo /joy
```

- ROS 2 `joy_node`(SDL2)는 자기가 시작한 뒤에 연결된 패드도 잡는다. Docker 안에서는 `/run/udev`와 `input` 그룹이
  필요하다(`docker-car-container`). 그룹이 없으면 아무것도 열지 못하고 log도 남기지 않는다.
- `autorepeat_rate`: 바뀐 것이 없어도 마지막 상태를 이 주기로 다시 publish한다. "패드 메시지가 0.5 s보다 새로운가"를
  보는 deadman gate에는 이것이 필요하다. 없으면 버튼을 누르고 있어도 패드가 죽은 것처럼 보인다.
- 버튼 번호(ROS 2 `joy_node`, xone 위의 Xbox 패드, 우리 차 기준): **A 0, B 1, X 2, Y 3, LB 4, RB 5**.
  우리 gate: **LB (4)를 누르고 있으면 manual 주행, RB (5)를 누르고 있으면 autonomous 주행**, 놓으면 정지. 축: 왼쪽 스틱
  0/1, LT 2(놓으면 1.0, 누르면 -1.0), 오른쪽 스틱 3/4, RT 5, d-pad 6/7. 자기 패드에서 확인한다. 버튼을 하나씩 한 번
  누르면서 `/joy`를 기록한다.

## 확인

- 패드 켜짐: `/dev/input/js0`가 있고, `ros2 topic hz /joy` ≈ autorepeat 주기다.
- 패드 꺼짐: gate가 "no pad"를 알리고 차를 멈춘 채로 둔다(`bench-test-safety`).
