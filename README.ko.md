<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./assets/logo-dark.png">
    <img src="./assets/logo-light.png" alt="UNICORN Racing" width="260">
  </picture>
</p>

<h1 align="center">RoboRacer Agent Kit</h1>

<p align="center">
  <b>RoboRacer 차 세팅을 AI 에이전트에게 맡기세요.<br>실제로 대회를 뛰는 팀의 노하우를 담았습니다.</b>
</p>

<p align="center">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-2ED47A">
  <img alt="ROS 2 Jazzy" src="https://img.shields.io/badge/ROS%202-Jazzy-6E8BFF">
  <img alt="Ubuntu 24.04" src="https://img.shields.io/badge/Ubuntu-24.04-E95420">
  <img alt="15 skills" src="https://img.shields.io/badge/skills-15-FFD166">
  <img alt="English | 한국어" src="https://img.shields.io/badge/docs-English%20%7C%20%ED%95%9C%EA%B5%AD%EC%96%B4-9FB0D6">
</p>

<p align="center">
  <a href="README.md"><b>English</b></a> ·
  <a href="#-사용법"><b>사용법</b></a> ·
  <a href="#-스킬"><b>스킬</b></a> ·
  <a href="#-차-점검하기"><b>차 점검하기</b></a> ·
  <a href="#-측정-설정이-바꾸는-것"><b>측정</b></a> ·
  <a href="https://hmcl-unist.github.io/unicorn-racing/"><b>블로그</b></a>
</p>

---

예전에는 **모든 것을 설치하는 스크립트 하나**를 나눠 줬습니다. 그런데 차마다 거의 다 깨졌습니다. Ubuntu 버전이
다르고, WiFi 칩이 다르고, 인터페이스 이름이 다르고, 센서가 달랐기 때문입니다. 그래서 이 킷은 스크립트 대신
**노하우**를 담았습니다. 무엇을 왜 설정하는지, 우리 차에서 실제로 동작한 예제, 그리고 확인하는 방법입니다.
**여러분의 에이전트**(Claude Code, Codex, Cursor 등)가 이것을 읽고 눈앞의 차에 맞게 적용합니다.

<table>
<tr>
<td width="33%" valign="top">

**📚 스킬 15개**<br>
USB 장치 이름, WiFi 지연부터 DDS, QoS, VESC, 받침대 위 첫 구동까지. 주제마다 폴더 하나, 영어와 한국어.

</td>
<td width="33%" valign="top">

**🧪 검증된 예제**<br>
udev 규칙, NetworkManager와 드라이버 설정, 핫스팟 전환 서비스, CycloneDDS 설정, 컨테이너 실행 스크립트, 받침대
시험 스크립트. 모두 우리 차에서 쓴 것입니다.

</td>
<td width="33%" valign="top">

**✅ 읽기 전용 점검기**<br>
`checks/car-check.sh`가 무엇이 끝났고 무엇이 빠졌는지 알려 줍니다. 항목마다 PASS / WARN / FAIL과 읽어야 할
스킬이 나옵니다.

</td>
</tr>
</table>

## 🚀 사용법

### 1. 에이전트에게 맡기기

차(또는 SSH로 접속하는 노트북)에 킷을 받고, 거기서 에이전트를 열어 이렇게 말합니다.

```text
AGENTS.ko.md를 읽고 이 킷으로 이 차를 세팅해 줘.
먼저 현황 조사와 checks/car-check.sh부터 하고, 무언가 바꾸기 전에는 나에게 물어봐.
```

에이전트는 [`AGENTS.ko.md`](AGENTS.ko.md)를 따릅니다. 먼저 살펴보고, 팀만 아는 것(차 이름, WiFi, 센서)은 묻고,
한 번에 한 주제씩 바꾸고, 단계마다 확인하고, 바꾼 것을 `~/CAR_SETUP_LOG.md`에 남깁니다.

### 2. 스킬로 설치하기

[`skills/`](skills)의 폴더 하나하나가 [Claude Code 스킬](https://docs.claude.com/en/docs/claude-code/skills)이기도
합니다. 한 번 설치해 두면 "VESC가 안 잡힌다", "WiFi가 끊긴다" 같은 이야기가 나올 때 에이전트가 맞는 스킬을 불러옵니다.

```bash
git clone https://github.com/unicorn-racing/roboracer-agent-kit.git
mkdir -p ~/.claude/skills && cp -r roboracer-agent-kit/skills/* ~/.claude/skills/
```

각 폴더의 `SKILL.ko.md`가 한국어판입니다.

### 3. 차 점검하기

```bash
cd roboracer-agent-kit/checks
./car-check.sh                                                      # 호스트: 장치, WiFi, OS, DDS, 패드
CHECK_DEVICES="/dev/VESC /dev/IMU" CHECK_CONTAINER=car-stack ./car-check.sh   # + 스택 컨테이너
CHECK_TOPICS="/scan:10 /imu/data:100" CHECK_ROS_EXEC="docker exec car-stack bash -lc" ./car-check.sh   # + 토픽 주기
```

세팅 **전**에 돌려서 차가 어떤 상태인지 보고, **후**에 돌려서 끝났음을 확인합니다. sudo가 필요 없고 아무것도
바꾸지 않습니다. 종료 코드는 FAIL 개수입니다.

## ✅ 차 점검하기

배터리를 뺀 우리 차에서 나온 결과입니다.

```text
== USB devices (usb-devices-udev)
  FAIL  /dev/VESC missing (device unplugged, unpowered, or no udev rule)  → usb-devices-udev
  PASS  /dev/IMU -> /dev/ttyACM0, read/write for racer
== WiFi (wifi-low-latency)
  PASS  power save off now (wlo1)
  PASS  iwlwifi power_save=N
  WARN  a conf.d file still sets powersave = 3 (wins or loses by file order)  → wifi-low-latency §1
== OS (os-reliability)
  WARN  suspend.target is 'static' (not masked)  → os-reliability
  WARN  CPU governor 'powersave', profile balanced  → os-reliability
== Topic rates (bench-test-safety, lidar-imu-setup)
  PASS  /imu/data 200.271 Hz (want ≥ 100)
  FAIL  /scan: no messages  → the skill of that sensor

12 PASS, 11 WARN, 2 FAIL
```

**FAIL**은 차에 필요한 것이 고장 났거나 빠졌다는 뜻입니다. **WARN**은 이 킷의 권장 사항을 아직 따르지 않았다는
뜻입니다. 고치거나, 따르지 않기로 했다면 그 이유를 로그에 적습니다.

## 📊 측정: 설정이 바꾸는 것

어떤 설정은 차가 **아예 동작하게** 만듭니다(고정 장치 이름, 배터리로 켜지기, 핫스팟). 이런 것은 `car-check.sh`가
확인합니다. 다른 설정은 **얼마나 잘 도는지**를 바꿉니다. 이런 것은 했을 때와 안 했을 때를 직접 쟀습니다.

| 설정 | 안 했을 때 | 했을 때 | 스킬 |
|---|---|---|---|
| WiFi 절전 끄기 (NetworkManager + Intel 드라이버) | 최대 ping **39 ms** | **3 ms** | [wifi-low-latency](skills/wifi-low-latency/SKILL.ko.md) |
| WiFi 인터페이스 절전 켬 → 끔, 우리 차, 20 ms마다 ping | p99 **11.4 ms**, 최대 **53 ms** | p99 2.1~2.8 ms, 최대 2.6~9.2 ms | [wifi-low-latency](skills/wifi-low-latency/SKILL.ko.md) |
| Fast DDS(기본값) 대신 CycloneDDS + loopback 설정, 프로세스 60개 | 4.3코어 · 2.9 GB · p99 **85 ms** | 2.1코어 · 1.4 GB · p99 **2.3 ms** | [dds-benchmark](skills/dds-benchmark/SKILL.ko.md) |
| 같은 비교, 프로세스 100개 | 9.3코어 · 6.1 GB · **연결 31% 누락** | 5.1코어 · 2.8 GB · **모두 연결** | [dds-benchmark](skills/dds-benchmark/SKILL.ko.md) |
| CycloneDDS 설정에 `MaxAutoParticipantIndex 200` (프로세스 60개) | **60개 중 28개가 시작 못 함** | 모두 시작 | [ros2-dds-qos](skills/ros2-dds-qos/SKILL.ko.md) |
| WiFi 같은 링크(손실 1%)로 9 KB scan 보내기: reliable → best effort | p99 **136~242 ms** | p99 **3 ms**, 대신 scan **7~8%** 손실 | [dds-benchmark](skills/dds-benchmark/SKILL.ko.md) |
| CycloneDDS 소켓 버퍼를 `min="10MB"` 대신 `max="10MB"`로 (rmem_max 4 MB) | **노드가 하나도 안 뜸** | 정상 | [ros2-dds-qos](skills/ros2-dds-qos/SKILL.ko.md) |
| 제어기 노드 안의 30 ms 작업: single-threaded executor → callback group (C++) | 100 Hz 루프 p99 **31.6 ms**, **틱 30% 손실** | p99 **1.0 ms**, 손실 없음 (Python은 GIL 때문에 여전히 15.6 ms) | [control-loop-timing](skills/control-loop-timing/SKILL.ko.md) |
| CPU가 바쁠 때: 보통 우선순위 → 제어 루프에 `SCHED_FIFO` | p99 **2.9 ms** | p99 **0.014 ms** | [control-loop-timing](skills/control-loop-timing/SKILL.ko.md) |
| 우리 NUC에 전체 부하, 차체 덮개 없음 (발열) | 49 °C | **2분 만에 93 °C, 1분에 throttle 112번** | [os-reliability](skills/os-reliability/SKILL.ko.md) |

<p align="center">
  <img src="skills/dds-benchmark/results/2026-11-28-ryzen-8cores/dds-scaling.gif" alt="DDS 확장성: 프로세스 10~100개에서 CPU, 메모리, 지연, 연결" width="100%">
  <img src="skills/control-loop-timing/results/2026-11-29-ryzen-4cores/loop-timing.png" alt="100 Hz 제어 루프: 무엇이 막고 무엇이 고치는가" width="100%">
</p>

여러분의 차에서 다시 재 보세요(Docker만 있으면 되고, 분리된 네트워크에서 돕니다).

```bash
cd bench && CPUS=0-7 ./run.sh && ./qos_link.sh && ./loop_timing.sh
sudo skills/wifi-low-latency/test/wifi_ab.sh          # WiFi 절전 끄기 vs 켜기, 약 2분
skills/os-reliability/test/thermal_log.sh 600         # 실제 주행 중 발열과 throttling
python3 skills/latency-budget/test/stamp_check.py     # 달리는 차의 모든 stamp 토픽 나이
```

## 🧭 스킬

| | 스킬 | 얻는 것 |
|---|---|---|
| 0 | [car-bringup-overview](skills/car-bringup-overview/SKILL.ko.md) | 차 현황 조사, 작업 순서, 완료 기준 |
| **하드웨어와 OS** | | |
| 1 | [usb-devices-udev](skills/usb-devices-udev/SKILL.ko.md) | 절대 뒤바뀌지 않는 `/dev/VESC`, `/dev/IMU`, `chmod` 없는 권한 |
| 2 | [os-reliability](skills/os-reliability/SKILL.ko.md) | 절전 끄기, 배터리를 꽂으면 켜지기, CPU 최고 성능, USB 절전 끄기, 업데이트 정책, 로그, SSH |
| **네트워크** | | |
| 3 | [wifi-low-latency](skills/wifi-low-latency/SKILL.ko.md) | WiFi 절전 끄기(최대 ping **39 → 3 ms**), 고정 주소, 센서 유선 연결 |
| 4 | [hotspot-fallback](skills/hotspot-fallback/SKILL.ko.md) | 아는 WiFi가 없으면 차가 스스로 핫스팟을 연다. 모니터 없이 어디서나 접속 |
| **ROS와 소프트웨어** | | |
| 5 | [docker-car-container](skills/docker-car-container/SKILL.ko.md) | 시리얼 장치, 패드, 나중에 꽂는 장치까지 보이는 ROS 컨테이너 |
| 6 | [ros2-dds-qos](skills/ros2-dds-qos/SKILL.ko.md) | DDS는 차 안에만, 서로 맞는 QoS, 버퍼, 대회장에서의 domain |
| 7 | [viewer-isolation](skills/viewer-isolation/SKILL.ko.md) | 차를 느리게 하거나 멈출 수 없는 대시보드와 뷰어 |
| 📊 | [dds-benchmark](skills/dds-benchmark/SKILL.ko.md) | **측정 결과**: 10~100개 프로세스에서 Fast DDS와 CycloneDDS 비교, 손실 링크에서의 QoS |
| ⏱️ | [control-loop-timing](skills/control-loop-timing/SKILL.ko.md) | **측정 결과**: 100 Hz 제어기가 틱을 놓치는 원인과 해결 |
| ⏱️ | [latency-budget](skills/latency-budget/SKILL.ko.md) | 센서 stamp → 바퀴: 잰 지연, stamp 점검 도구, 녹화의 비용 |
| **주행** | | |
| 8 | [gamepad-xbox](skills/gamepad-xbox/SKILL.ko.md) | Xbox 무선 패드, `joy_node`, deadman 버튼 |
| 9 | [vesc-setup](skills/vesc-setup/SKILL.ko.md) | 펌웨어 6.05, Read 후 Write, FOC, 서보, timeout, ERPM gain |
| 10 | [lidar-imu-setup](skills/lidar-imu-setup/SKILL.ko.md) | 라이다 네트워크, 수평 맞추기, IMU 축, 장착 TF, 타임스탬프 |
| 11 | [bench-test-safety](skills/bench-test-safety/SKILL.ko.md) | 받침대 위 첫 구동과 측정: 지연, 상승, timeout, gate |

스킬은 모두 **왜** → **어떻게**(예제 포함) → **확인** → **함정** 순서입니다.

## 🏎️ 시험한 환경

| | |
|---|---|
| 컴퓨터 | Intel NUC (Core Ultra 7), Ubuntu 24.04, 커널 7.0 |
| ROS | Docker 안의 ROS 2 Jazzy, CycloneDDS |
| 구동 | VESC (펌웨어 6.05), Xbox 무선 패드 (xone) |
| 센서 | Livox Mid-360, Hokuyo UST, Lord MicroStrain IMU, VESC IMU |
| 네트워크 | Intel AX211 WiFi, 팀 공유기 + 차 자체 핫스팟 |

다른 하드웨어도 같은 방식으로 됩니다. 무엇을 바꿔야 하는지는 각 스킬에 적혀 있습니다. 시험해 본 환경을 알려 주세요.

## 🤝 기여하기

더 좋은 설정, 새로 발견한 함정, 다른 컴퓨터(Jetson, 다른 미니 PC) 경험이 있다면 해당 스킬에 pull request를 보내
주세요. 무엇을 어떤 하드웨어에서 쟀는지 함께 적어 주세요. 영어와 한국어 둘 다면 좋고, 하나만이어도 괜찮습니다.

## 📄 라이선스

[MIT](LICENSE) © UNICORN Racing (HMCLab, UNIST).
[UNICORN Racing 블로그](https://hmcl-unist.github.io/unicorn-racing/)를 운영하는 팀이 만들었습니다.
