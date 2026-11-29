---
name: latency-budget
description: 차가 움직일 때 그 정보가 얼마나 오래된 것인지 안다. 센서 time stamp, driver와 전송 지연, localization과 제어 계산, 구동 지연, bag 기록이 더하는 지연을 다루고, stamp가 있는 모든 topic을 읽기만 하며 검사하는 도구와 우리가 잰 숫자도 들어 있다. 빠를 때 차가 흔들리거나 코너를 질러 갈 때, localization이 밀려 보일 때, 제어기의 지연 보상을 맞추기 전에 쓴다.
---

# Latency budget: 센서에서 바퀴까지

6 m/s에서는 지연 50 ms마다 0.3 m를 지난 정보로 달린다. 지연은 여러 곳에 숨어 있고, 일부는
**time stamp** 안에 있다. 28 ms 늦게 stamp된 scan은 localization에게 28 ms 더 뒤에 있는 차처럼 보인다.

## 지연 사슬과 우리가 잰 것

| 단계 | 무엇을 재나 | 우리 차에서 잰 값 |
|---|---|---|
| 센서 stamp와 실제 시각 | driver의 stamp 규칙 | Hokuyo: header stamp가 **28.18 ms 늦음**. 고치지 않으면 localization 오차 중앙값이 두 배인 0.077 m가 됨 (racestack `docs/slam/REAL_CAR.md`) |
| | | Livox Mid-360 2D slice: 100 ms frame의 **시작**에 stamp됨. SLAM은 scan마다 **~102 ms** 지난 것을 봄 |
| Driver → node (도착 때 나이) | `stamp_check.py`: 받은 시각 − stamp | MicroStrain IMU 200 Hz: p50 **1.0 ms**, p99 8.2 ms. 간격 p99 = 평균의 2.4배 (USB) |
| 차 안의 DDS 전송 | `dds-benchmark` | CycloneDDS loopback으로 p50 29-50 µs, Fast DDS 60개 프로세스에서 p99 최대 85 ms |
| Localization / planning / 제어 계산 | 스택 자체의 지연 topic, `control-loop-timing` | SLAM graph를 scan callback 안에서 바로 돌림: 0.5-1.4 s. worker thread에서: ≤ 10 ms |
| 명령 → 바퀴 (VESC) | `bench-test-safety` step test | 처음 움직임 **24-64 ms**, 10-90 % 상승 **60-80 ms** |
| 전체 loop, 주행에서 식별 | 로그로 지연 식별 | 구동 지연 **40-80 ms** (live stack). 지연을 +60 ms 더하면 완주가 60/60 → 50/60 lap (racestack `docs/next/RESULTS.md`) |

## 자기 차에서 stamp 재기 (읽기만 한다)

```bash
python3 test/stamp_check.py                    # every topic with a header, 10 s
python3 test/stamp_check.py /scan /imu/data --seconds 30
```

rate, 간격 jitter(p99 / 평균), **도착 때 나이**(p50 / p99)를 출력한다. 이렇게 읽는다.

- 나이 ≈ 센서 주기 하나 이상(예: 10 Hz lidar면 ~100 ms): stamp가 frame의 시작이다. 실제 측정 시각이 어디인지
  정하고(frame의 가운데?) driver나 첫 소비자에서 **한 번만** 고친다.
- 몇 분에 걸쳐 나이가 흘러감: 센서가 자기 시계를 쓴다(PTP가 없는 Livox는 전원을 켠 뒤의 시간을 stamp한다). 시계를
  맞추거나(Mid-360은 PTP / `ptp4l`) 도착할 때 다시 stamp한다.
- `stamp 0 (not set)`: publisher가 stamp를 넣지 않는다(우리 SLAM의 `/map`이 그렇다). 지도에는 괜찮지만, 시간으로
  합치는 데이터에는 틀린 것이다.
- 간격 p99 ≫ 평균: driver나 USB가 몰아서 보낸다. 200 Hz IMU에는 괜찮고, 40 Hz scan에는 문제다.

나이는 같은 컴퓨터에서만(또는 시계를 맞췄을 때만) 뜻이 있다. 차에서 돌린다.

## Bag 기록에도 비용이 든다

`ros2 bag record`는 모든 것을 subscribe하고, 같은 CPU와 DDS 위에서 디스크에 쓴다.

- racestack의 SLAM 스택 전체(시뮬레이션)에서: recorder가 `/scan` + topic 15개를 기록하면 **런마다 scan 230-270개가
  50 ms 넘게 늦게 왔고, p99는 80-113 ms**였다. recorder가 없으면 늦은 것이 없었다(racestack `docs/slam/RESULTS.md` §8.11).
- 차와 비슷하게 만든 합성 graph에서(`bench/record_cost.sh`, 4코어, point cloud 5 MB/s, CycloneDDS loopback):
  모두 기록하니 `/scan` p99가 0.2에서 0.6 ms로 올랐고, 손실은 없었고, recorder는 0.03 cores를 썼다
  ([results](results/2026-11-29/record-cost.jsonl)). 가벼운 graph를 빠른 PC에서 돌리면 비용이 대부분 가려진다.
  자기 스택에서 recorder를 켜고 끄며, 스택의 scan 지연 지표로 잰다.
- 필요한 것만 기록하고(cloud가 필요 없으면 `--exclude-topics /livox/lidar`), MCAP storage를 쓰고, 센서 topic은
  best-effort QoS로 override하고, recorder는 Ctrl-C(SIGINT)로 멈춰서 파일이 제대로 닫히게 한다.
  (합성 메시지는 거의 0이라서, 압축한 크기는 실제 데이터에 대해 아무것도 말해 주지 않는다.)

## 확인

제어기의 모든 입력은 도착 때 나이가 제어기 주기 하나보다 작거나, 알고 있고 고친 offset을 가진다.
차의 지연 보상은 짐작이 아니라 잰 명령 → 바퀴 지연을 쓴다.
