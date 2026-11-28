---
name: usb-devices-udev
description: udev 규칙으로 차의 USB 시리얼 장치(VESC, IMU, 무선 수신기)에 /dev/VESC 같은 바뀌지 않는 이름과 맞는 권한을 줘서, ttyACM0/ttyACM1이 뒤바뀌지 않고 아무도 sudo chmod를 하지 않게 한다. 드라이버가 엉뚱한 장치를 열거나, "permission denied"가 나거나, 재부팅 뒤 장치 이름이 바뀔 때 쓴다.
---

# USB 장치: 바뀌지 않는 이름과 권한

## 왜

`/dev/ttyACM0`, `ttyACM1`은 장치가 나타난 순서대로 번호가 붙는다. IMU를 VESC보다 먼저 켜면 번호가 뒤바뀐다.
그러면 VESC 드라이버가 IMU를 열고 "device busy"로 실패하거나, 더 나쁜 일이 생긴다. 우리 차에서는 스택의 기본
설정이 VESC를 `/dev/ttyACM0`로 잡았는데, 그것이 IMU였다.

## 장치 찾기

```bash
for d in /dev/ttyACM* /dev/ttyUSB*; do echo "== $d"; udevadm info -q property -n $d | grep -E 'ID_VENDOR_ID|ID_MODEL_ID|ID_SERIAL_SHORT|ID_VENDOR=|ID_MODEL='; done
udevadm info -a -n /dev/ttyACM0 | grep -E 'ATTRS\{(idVendor|idProduct|serial|manufacturer|product)\}' | head
ls -l /dev/serial/by-id/
```

알려진 id:

| 장치 | idVendor:idProduct | 메모 |
|---|---|---|
| VESC (STM32 virtual COM) | `0483:5740` | **우리 MicroStrain IMU와 id가 같다** (우리 차에서 확인) |
| Lord MicroStrain IMU | 우리 것은 `0483:5740` | `manufacturer` = "Lord Microstrain": VESC와 다른 유일한 문자열 |
| ELRS / CP210x 수신기 | `10c4:ea60` | CP210x 어댑터면 무엇이든 걸린다 |
| FTDI FT232 | `0403:6001` | 낮은 지연을 위해 `latency_timer=1`로 설정 |
| blink(1) 상태 LED | `27b8:01ed` | USB HID, 시리얼이 아니다 |

## 규칙

유일한 것으로 맞춘다. 두 장치가 vendor:product를 같이 쓰면(VESC와 MicroStrain) 그것만으로는 **부족하다**.
`manufacturer`를 더하거나, 가장 좋게는 `serial`을 더한다. 템플릿: [examples/99-roboracer.rules](examples/99-roboracer.rules).

```bash
sudo cp examples/99-roboracer.rules /etc/udev/rules.d/   # edit serials/names first
sudo udevadm control --reload-rules && sudo udevadm trigger
```

권한: 우리는 이 몇 개 장치에 `MODE="0666"`을 쓴다(단순하고, Docker 안에서 어떤 사용자로도 된다). 더 깔끔한 방법은
`GROUP="dialout", MODE="0660"`과 `sudo usermod -aG dialout $USER`다(로그아웃했다가 다시 로그인한다). 하나를 골라
기록에 적는다. `sudo chmod 666 /dev/ttyACM0`는 절대 하지 않는다. 다음에 다시 꽂으면 사라진다.

그다음 드라이버가 이 이름을 쓰게 한다. VESC 드라이버는 `port: /dev/VESC`, MicroStrain은 `port: /dev/IMU`
(또는 `/dev/serial/by-id/...` 경로. 이것도 바뀌지 않고 규칙이 필요 없다).

## Check

```bash
ls -l /dev/VESC /dev/IMU             # both exist and point to different ttyACM*
# unplug both, plug the IMU first, then the VESC (or power the car in the other order): the names follow the device
```

## 함정

- 메인 배터리로만 전원을 받는 VESC는 배터리를 빼면 사라진다. 그때는 `/dev/VESC`가 없는 것이 정상이다.
- `ATTRS{manufacturer}=="STMicroelectronics"`만 있는 규칙은 다른 STM32 보드(flight controller, IMU)에도 걸린다.
  serial을 알게 되면 더한다.
- `ATTRS{serial}`은 tty에서 두 단계 위인 USB 장치에 있다. `udevadm info -a`가 그 사슬을 보여 준다.
- Docker에서는 `/dev`(또는 그 장치)를 넘겨줘야 symlink가 보인다. `docker-car-container`를 본다.
