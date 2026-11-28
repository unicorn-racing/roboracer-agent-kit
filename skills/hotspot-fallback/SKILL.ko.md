---
name: hotspot-fallback
description: 모니터나 키보드 없이 어디서든 차에 접속할 수 있게 한다. 차는 팀이 아는 WiFi에 붙고, 잡히는 WiFi가 없으면 자기 WiFi hotspot을 연다(NetworkManager). hotspot을 쓰는 노트북이 없으면 아는 WiFi로 돌아간다. 첫 부팅 빠른 시작도 담았다. 새 차를 세팅할 때, 대회에 갈 때, "네트워크에서 차를 못 찾겠다"고 할 때 쓴다.
---

# 아는 WiFi, 없으면 차의 hotspot

## 왜

트랙에서는 라우터가 내 것이 아니고, 차에 모니터를 꽂는 일은 절대 하고 싶지 않다. 이렇게 해 두면 차에는 늘
접속할 수 있다. 아는 WiFi가 잡히면 거기에 붙고, 아니면 자기 hotspot을 연다(차는 `10.42.0.1`).

## 예제의 동작 (`examples/ur-netpilot`, 100줄 남짓한 shell script + systemd service)

- 아는 WiFi가 잡힌다 → 거기에 붙는다(우선하는 WiFi는 `autoconnect-priority 100`, 나머지는 0).
- **10 s** 동안 아는 WiFi가 없으면(보이기는 하는데 붙지 못하면 **30 s** 뒤) → hotspot을 연다
  (profile `ur-hotspot`, 이름은 hostname, 호환성 때문에 기본은 2.4 GHz, WPA2, 무작위 비밀번호).
- hotspot 상태에서 **붙은 노트북이 없으면** **2 min**마다 다시 스캔하고 가장 좋은 아는 WiFi로 돌아간다.
  노트북이 붙어 있으면 절대 바꾸지 않는다(차와의 연결이 끊긴다).
- `ur-netpilot test 180`: 3 min 동안 hotspot을 열고 저절로 돌아온다. 원격에서 해 봐도 안전하다.
- 비밀번호는 설치할 때 만들어져 `/etc/ur-netpilot/hotspot.psk`에 둔다(root만 읽고, repo에는 절대 넣지 않는다).
  `sudo ur-netpilot password`. 우선 WiFi: `sudo ur-netpilot router SSID [PASSWORD]`.

```bash
sudo ./examples/install.sh [HOTSPOT_SSID] [ROUTER_SSID] [bg|a]   # defaults: hostname, the WiFi in use now, bg
systemctl status ur-netpilot; journalctl -u ur-netpilot -f
sudo ./examples/uninstall.sh
```

시간 값은 `/etc/ur-netpilot/netpilot.conf`에 있다(`FAST=10 WAIT=30 RESCAN=120`).

## 새 차로 빠르게 시작하기

1. netpilot을 한 번 설치한다(키보드와 모니터, 또는 Ethernet을 쓰는 마지막 순간이다).
2. 아무 데서나 차 전원을 켠다. ~10 s 안에 차 이름으로 된 hotspot이 열린다.
3. 노트북에서 거기에 붙고 `ssh <user>@10.42.0.1`.
4. 대회장 WiFi를 알려 준다: `sudo ur-netpilot router "<venue-ssid>" "<password>"`. hotspot에서 연결을 끊거나
   다음에 부팅하면 그 WiFi로 옮겨 간다.

## script를 쓰기 싫다면 NetworkManager만으로

```bash
nmcli connection add type wifi ifname <wifi-if> con-name car-hotspot autoconnect no ssid <car-name> \
  802-11-wireless.mode ap 802-11-wireless.band bg ipv4.method shared ipv4.addresses 10.42.0.1/24 \
  ipv6.method disabled wifi-sec.key-mgmt wpa-psk wifi-sec.psk "<8+ chars>"
nmcli connection up car-hotspot            # manual; the script adds the "only when no known WiFi" logic
```

## 확인

- 라우터로 붙어 있는 상태에서 `sudo ur-netpilot test 120`: 차의 hotspot이 나타났다가 차가 돌아온다.
- 아는 WiFi가 없는 곳에서 차 전원을 켠다: ~15 s 안에 hotspot이 뜨고 10.42.0.1로 `ssh`가 된다.

## 함정

- 지금 바꾸고 있는 WiFi를 거쳐 SSH로 이 작업을 하면 세션이 끊긴다. 저절로 돌아오는 `test N`을 쓴다.
- 5 GHz hotspot은 regulatory domain이 맞아야 한다(`wifi-low-latency`). 2.4 GHz는 어디서나 되지만 대회장에서는
  붐빈다. WiFi 칩 중 상당수는 client와 access point를 동시에 하지 못한다. 차는 둘 중 하나만 된다.
- 같은 SSID로 저장된 profile이 여럿 있으면 우선순위가 꼬인다. SSID 하나에 profile 하나만 둔다(`nmcli connection show`).
- `ipv4.method shared`는 노트북용 DHCP 서버를 돌린다. 차는 계속 `10.42.0.1`이다.
