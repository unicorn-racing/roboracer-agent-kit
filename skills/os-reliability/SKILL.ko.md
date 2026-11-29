---
name: os-reliability
description: 차의 Ubuntu 컴퓨터를 가전제품처럼 동작하게 한다. 잠들지 않고, 배터리를 꽂으면 켜지고, CPU를 최고 속도로 돌리고, USB 장치를 깨어 있게 하고, 대회 중에 커널을 업데이트하지 않고, 로그 크기를 제한하고, SSH는 키로만 받고, 시간을 맞춘다. 차를 세팅할 때, 또는 "응답이 없다", "혼자 재부팅됐다", "디스크가 찼다", "업데이트 후 드라이버가 사라졌다"고 할 때 쓴다.
---

# 가전제품 같은 OS

항목마다 무엇을, 왜, 어떻게, 확인을 적었다. 맞는 것만 적용하고, 바꾼 것은 모두 `~/CAR_SETUP_LOG.md`에 적는다.

## 배터리를 꽂으면 켜지기 (BIOS)

NUC: BIOS → Power → **After Power Failure: Power On**. 그러면 배터리를 꽂는 것만으로 차가 부팅한다. 경기 중인
차에서 버튼을 누를 일이 없다. Linux에서는 확인할 수 없으니 사용자에게 확인해 달라고 한다.

## 잠들지 않기

```bash
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
```
데스크톱의 "절전 안 함"은 사용자 세션 하나에만 걸린다. mask는 전부에 걸린다. 확인: `systemctl is-enabled suspend.target` → `masked`.

## 경기 중에는 CPU 최고 속도

```bash
powerprofilesctl set performance              # Ubuntu with power-profiles-daemon (persists)
cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor | sort | uniq -c
```
daemon이 없으면 systemd unit에서 `cpupower frequency-set -g performance`(패키지 `linux-tools-common`).
`powersave` governor는 제어 루프에 지연 흔들림(jitter)을 더한다. 어떤 팀은 제어 노드를 코어에 묶고
`chrt -f`(real-time 우선순위)도 쓴다. 측정을 해 보고 나서만 한다. 코어 구성은 CPU마다 다르다.

## USB 장치는 깨어 있게

Linux는 쉬고 있는 USB 장치를 2 s 뒤에 재운다(`/sys/module/usbcore/parameters/autosuspend`). 잠든 USB-Ethernet
어댑터나 serial 장치는 깨어나는 지연을 더하거나 끊긴다. 전체에 걸려면 커널 명령줄에 `usbcore.autosuspend=-1`
(`/etc/default/grub` → `GRUB_CMDLINE_LINUX_DEFAULT`, `sudo update-grub`, 재부팅), 장치별로 하려면 udev로
(`ATTR{power/control}="on"`, `usb-devices-udev/examples/99-roboracer.rules` 참고).
확인: `cat /sys/bus/usb/devices/*/power/control | sort | uniq -c` (모두 `on`).

## 예고 없는 업데이트 막기

unattended upgrades는 새 커널을 깔 수 있다. 그러면 다음 부팅에서 커널 밖 드라이버(DKMS로 넣은 Xbox 패드의 `xone`,
일부 WiFi 드라이버)가 없을 수 있다. 대회 전에:
```bash
sudo apt-mark hold linux-image-generic linux-headers-generic   # or disable unattended-upgrades on race cars
dkms status                                                   # after any kernel update: every module "installed" for the new kernel
```
업데이트는 일부러, 집에서 하고, 그다음 패드와 WiFi와 센서를 시험한다.

## 디스크를 채울 수 없는 로그

`/etc/docker/daemon.json` ([예제](examples/daemon.json)): `"log-driver": "json-file", "log-opts": {"max-size": "20m", "max-file": "3"}`
(docker를 다시 시작한다. 새 컨테이너부터 적용된다). journald: `/etc/systemd/journald.conf.d/size.conf`에 `SystemMaxUse=500M`.
Rosbag과 지도는 따로 폴더를 두고 팀이 정리한다.

## SSH

내 키가 되는 것을 확인한 뒤에 키로만 받는다: `ssh-copy-id user@car`, 그다음
`/etc/ssh/sshd_config.d/10-keys-only.conf`에 `PasswordAuthentication no`, `sudo systemctl reload ssh`. 비밀번호는
alias(`sshpass -p ...`)나 repo에 절대 넣지 않는다. 이 설정을 바꿀 때는 들어갈 길을 하나 남겨 둔다(두 번째로 열어 둔 세션).

## 시간

`timedatectl`이 `System clock synchronized: yes`라고 해야 한다. 센서 데이터를 나누는 여러 컴퓨터(차 + 노트북
기록)는 시계가 같아야 한다. `chrony`를 쓰고, 인터넷이 없으면 차의 hotspot에서 차를 서버로 둔다. 시간이 맞지 않는
두 기계의 ROS time stamp는 TF와 message filter를 실패하게 만든다.

## 데스크톱

`/etc/gdm3/custom.conf`의 `WaylandEnable=false`는 일부 NUC에서 원격 GUI 도구에 도움이 된다. 화면 없이 쓰는 차는
`multi-user.target`으로 부팅해(`sudo systemctl set-default multi-user.target`) 메모리와 CPU를 아낄 수 있다.

## 발열 (우리 차에서 측정)

차체 안의 NUC는 뜨거워지고, 뜨거운 CPU는 느려진다. 그러면 차가 가장 바쁠 때 제어기와 SLAM이 받는 CPU가 줄어든다. 우리 차
(Core Ultra 7, 받침대 위, **차체 덮개 없음**)에서 모든 코어에 부하를 주었더니 **2분 만에 49 → 93 °C, 여전히 오르는 중**이었고,
클럭은 3.3 → 3.1 GHz로 내려갔으며 **1분 동안 thermal throttle이 112번** 일어났다(부팅 후 누적 약 149 000번). 차체를 덮고
10분 경기를 뛰면 더 나빠진다.

```bash
./test/thermal_log.sh 600          # 실제 주행 중, 차체를 덮은 채로: 클럭, 온도, throttle 횟수
LOAD=1 ./test/thermal_log.sh 120   # 받침대에서 모든 코어에 부하를 주는 시험 (스스로 끝난다)
```

해결: 차체에 공기 길을 낸다(NUC 팬 가까이에 들어오고 나가는 구멍). BIOS 팬 설정을 performance로 한다. 차에서 쓸데없는 부하를
줄인다(빌드와 녹화는 다른 곳에서). CPU `performance` 프로필은 더 뜨겁게 만든다. 냉각과 함께 쓰고 `thermal_log.sh`로 확인한다.
`car-check.sh`는 부팅 후 throttling이 있었으면 경고한다.

## 점검 목록

```bash
systemctl is-enabled suspend.target                 # masked
powerprofilesctl get                                # performance
cat /sys/module/usbcore/parameters/autosuspend      # -1 (or per-device "on")
apt-mark showhold                                   # kernel held during the season (if chosen)
docker info | grep -i 'logging driver'; cat /etc/docker/daemon.json
grep -r PasswordAuthentication /etc/ssh/sshd_config.d/
timedatectl | grep synchronized
```
