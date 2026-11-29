---
name: wifi-low-latency
description: 차의 WiFi를 빠르고 고르게 만들고(NetworkManager와 Intel 드라이버의 power save 끄기, Bluetooth 끄기, DHCP reservation으로 고정 주소), 유선 센서 연결(라이다 Ethernet)이 기본 경로가 되지 않게 설정한다. ping이 느리거나 튈 때, 텔레메트리가 멈출 때, 라이다 연결이 경로를 가로챌 때 쓴다.
---

# 낮은 지연의 WiFi와 유선 센서 연결

## 왜

power saving이 켜져 있으면 WiFi 칩이 패킷 사이에 잠들고, 깨는 데 수십에서 수백 ms가 걸린다. 우리 NUC(Intel
AX211)에 노트북에서 잰 값: **ping 최대 39 ms → 8.8 ms(NetworkManager power save 끄기) → 3 ms(드라이버 power save도
끄기)**. 차**와** 차를 보는 노트북 양쪽에서 한다.

## 1. NetworkManager power save 끄기 (모든 칩)

```bash
printf '[connection]\nwifi.powersave = 2\n' | sudo tee /etc/NetworkManager/conf.d/wifi-powersave-off.conf
grep -rn powersave /etc/NetworkManager/conf.d/          # 2 = disable, 3 = enable: remove any file that sets 3
sudo systemctl restart NetworkManager                   # drops WiFi for a few seconds: warn the user
```

Ubuntu에는 `default-wifi-powersave-on.conf`(`wifi.powersave = 3`)가 들어 있다. 우리 파일이 이기는 것은 이름 순서
때문일 뿐이다. 의도가 분명하도록 기본 파일을 지우거나 이름을 바꾼다.

## 2. Intel 드라이버 power save 끄기 (`iwlwifi`; 결정적인 단계)

```bash
lspci -k | grep -iA3 net            # "Kernel driver in use: iwlwifi" → Intel
uname -r
```

`/etc/modprobe.d/iwlwifi.conf` ([예시](examples/iwlwifi.conf)):

```
options iwlwifi power_save=0
options iwlmvm power_scheme=1      # kernels before 6.17
# options iwlmld power_scheme=1    # 6.17 and newer use iwlmld for new chips: check `lsmod | grep iwlm`
```

재부팅으로 적용한다(또는 `sudo modprobe -r iwlmvm iwlwifi && sudo modprobe iwlwifi`. 이때 WiFi가 끊긴다).
Realtek/MediaTek 칩은 각자의 모듈 옵션이 있다. 칩에 맞게 찾아보거나, 1단계만 믿는다.

## 3. 선택 사항, 우리 차에서 잰 것

- 쓰지 않을 때는 **Bluetooth 끄기**: Intel WiFi+BT 겸용 칩은 안테나를 같이 쓴다. `sudo rfkill block bluetooth`
  (유지하려면 `sudo systemctl disable --now bluetooth` 또는 dispatcher 스크립트).
- TCP로 보내는 텔레메트리를 위해 **WiFi 서브넷의 TCP 재전송을 빠르게**: NetworkManager dispatcher 스크립트에서
  `ip route replace <subnet> dev <wifi-if> ... rto_min 50ms` ([예시](examples/99-wifi-tune)).
- **Regulatory domain** (`sudo apt install iw; iw reg get`; `sudo iw reg set KR`로 나라를 정하고, `/etc/modprobe.d/`에
  `options cfg80211 ieee80211_regdom=KR`로 유지한다): 정해지지 않으면("country 00") 5 GHz 채널이 적어지고, 5 GHz
  access point(핫스팟)가 시작되지 않을 수 있다.
- 스캔할 때의 MAC 무작위화는 일부 공유기와 주소 예약을 헷갈리게 할 수 있다:
  `NetworkManager.conf`에 `[device]\nwifi.scan-rand-mac-address=no`. 키는 **맞는 section**에 둔다.
  NetworkManager는 잘못 놓인 키를 조용히 무시하고, `journalctl -u NetworkManager`에 경고만 남긴다.

## 4. 고정 주소

공유기에서 차와 노트북마다 주소를 예약한다(MAC으로 DHCP reservation. MAC은 `ip link`로 본다). 그러면 차의 주소가
바뀌지 않고, 차에 정적 WiFi 설정이 필요 없다. 대회장에서는 공유기를 마음대로 할 수 없다. 그때는 차의
핫스팟(`hotspot-fallback`)이나 broadcast로 찾기(`viewer-isolation`)를 쓴다.

## 5. 유선 센서 연결 (Ethernet 라이다)

라이다 연결은 gateway 없는 사설 /24다. 절대 기본 경로가 되면 안 된다.

```bash
IF=enx001122334455     # the adapter: `ip -br link`; USB adapters get MAC-based names
nmcli connection add type ethernet ifname "$IF" con-name lidar-link \
  ipv4.method manual ipv4.addresses 192.168.0.20/24 ipv4.never-default yes ipv6.method disabled \
  connection.autoconnect yes
```

라이다의 서브넷을 쓴다. Hokuyo 공장 기본값은 192.168.0.10(호스트는 예를 들어 .20), Livox Mid-360은 192.168.1.1xx
(호스트는 192.168.1.5 또는 설정 파일에 적힌 값)다. 어댑터가 바뀌면 인터페이스 이름에 묶인 프로필이 더는 맞지
않는다. 대신 `802-3-ethernet.mac-address`로 묶거나, 어댑터 이름이 바뀐 것을 기록에 적는다.

## Check

```bash
iw dev <wifi-if> get power_save      # off   (or: iwconfig <if> | grep Power)
cat /sys/module/iwlwifi/parameters/power_save   # N
ping -c 200 -i 0.05 <car>            # from the laptop: max < 10 ms on an idle network
ip route                             # only the WiFi (or the uplink) has "default"
```

## 시험: 절전 켜기 vs 끄기

[test/wifi_ab.sh](test/wifi_ab.sh) (sudo, 약 2분, WiFi는 끊기지 않는다): 공유기(또는 지정한 주소)로 ping을 보내며 절전을
**끔 → 켬 → 끔** 순서로 바꾼다. 모드마다 드문 트래픽(0.2초 간격: 칩이 잠들 시간이 있다)과 촘촘한 트래픽(20 ms 간격)을 잰다.
끝나면 원래 설정으로 되돌린다. 인터페이스 설정(`iw`/`iwconfig`)만 바꾸고, §2의 드라이버 옵션은 모듈을 다시 올려야 하므로
그대로 둔다.

```bash
sudo ./test/wifi_ab.sh                 # 대상: WiFi의 기본 게이트웨이
sudo ./test/wifi_ab.sh <laptop-ip> 60  # 차 <-> 노트북 링크, 모드마다 60초
```

UNICORN Racing이 NUC(Intel AX211)에서 노트북으로 잰 결과: 절전을 켜면 최대 ping 39 ms, NetworkManager 절전을 끄면
8.8 ms, Intel 드라이버 절전까지 끄면 3 ms였다.

### 우리 차에서 잰 결과 (unicorn3, Intel AX211, 2026-11-29, 1회)

Intel 드라이버 옵션(§2)은 꺼 둔 채로, 인터페이스 절전만 켜고 껐다. 공유기까지의 ping:

| 절전 | 20 ms마다: p50 / p99 / 최대 | 200 ms마다: p50 / p99 / 최대 |
|---|---|---|
| 끔 | 1.13 / 2.76 / 9.2 ms | 1.13 / 2.17 / 2.8 ms |
| **켬** | 1.15 / **11.4 / 53.4 ms** | 1.20 / 2.39 / 2.4 ms |
| 다시 끔 | 1.13 / 2.13 / 2.6 ms | 1.11 / 1.82 / 3.1 ms |

![WiFi 절전 켬 vs 끔](results/2026-11-29-unicorn3/wifi-ab.gif)

중앙값은 그대로고 **꼬리**가 달라진다. 절전을 켜면 꾸준한 트래픽 중에 20~53 ms짜리 왕복이 몰려서 나타났다. 텔레메트리 프레임이나
원격 명령을 늦추는 종류의 멈춤이다. 잃은 패킷은 없었다. 드라이버 옵션까지 켠 상태(Ubuntu 기본값)에서는 팀이 최대 ping 39 ms를
잰 적이 있다(위). 원본 데이터: [results/2026-11-29-unicorn3/](results/2026-11-29-unicorn3/).
