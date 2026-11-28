---
name: dds-benchmark
description: 차의 스택에 맞는 ROS 2 middleware(Jazzy 기본값인 Fast DDS, 또는 CycloneDDS를 local-only 설정과 함께 또는 없이)와 QoS를 잰다. 같은 N개 프로세스 graph에서 지연, 손실, discovery 시간, CPU, 메모리를 재고, 손실이 있는 WiFi 같은 링크에서 reliable과 best effort를 비교한다. 우리가 잰 결과도 들어 있다. RMW_IMPLEMENTATION을 고르거나 바꿀 때, 노드를 늘릴수록 스택이 느려질 때, topic을 WiFi로 보내기 전에 쓴다.
---

# DDS와 QoS: 짐작하지 않고 잰다

"CycloneDDS를 써라"는 흔한 조언이다. 여기서는 그것을 직접 잰다. 같은 ROS 2 graph를 middleware마다 10개에서 100개
프로세스까지 돌리고, 손실이 있는 링크에서 QoS가 scan에 무엇을 하는지도 본다. 자기 컴퓨터에서 돌려(Docker만 있으면 된다) 비교한다.

![DDS scaling](results/2026-11-28-ryzen-8cores/dds-scaling.gif)

## 돌리기

```bash
cd skills/dds-benchmark/bench
./run.sh                                       # 5 cases x (fastdds, cyclone, cyclone-local), ~10 min, table at the end
REPEAT=2 CPUS=0-7 ./run.sh "small medium large xlarge" "fastdds fastdds-local cyclone cyclone-local"
./qos_link.sh                                  # reliable vs best effort over clean / 1 % / 5 % loss links, ~6 min
python3 plot_results.py out/<run>/results.jsonl   # charts + GIF (needs matplotlib)
```

- 모두 Docker 안의 **internal** network(`dds-bench`, 밖으로 가는 경로가 없다)에서 돈다. 트래픽이 차나 연구실
  네트워크에 닿지 않는다. `CPUS=0-7`은 차 컴퓨터처럼 코어 수를 제한한다.
- 프로세스 하나 = 노드 하나 = DDS participant 하나다. launch 파일이 노드마다 따로 실행 파일을 띄울 때와 같다.
  노드마다 topic 2-5개를 50 Hz로 publish하고(256 B, reliable, depth 10), topic마다 다른 프로세스에 subscriber가
  2-3개 있다. `bigmsg`: 1 MB를 10 Hz로(point cloud) + 9 KB를 40 Hz로(2D scan), subscriber 3개.
- 런마다 재는 것: 연결된 링크(subscriber가 데이터를 받음), 모두 연결될 때까지 걸린 시간, 지연 p50과 가장 나쁜
  topic의 p99, 손실, CPU(모든 프로세스의 합), 메모리(peak RSS의 합). 노드는 `bench/dds_bench/src/dds_bench.cpp`,
  graph는 `bench/orchestrate.py`다.

## 우리 결과 (Ryzen 9 7950X를 8코어로 제한, ROS 2 Jazzy, Fast DDS 2.14.7, CycloneDDS 0.10.5, 2번 돌린 중앙값)

| 프로세스 | 항목 | Fast DDS (기본값) | Fast DDS + `LOCALHOST` | CycloneDDS 기본 | CycloneDDS + [loopback 설정](bench/cyclonedds-local.xml) |
|---|---|---|---|---|---|
| 10 | CPU / 메모리 | 0.13 cores / 0.28 GB | 0.12 / 0.28 | 0.14 / 0.15 | **0.09 / 0.16** |
| 10 | 모두 연결까지 | 354 ms | 280 ms | 161 ms | **49 ms** |
| 30 | CPU / 메모리 | 1.22 / 1.07 GB | 1.22 / 1.06 | 1.54 / 0.56 | **0.69 / 0.56** |
| 30 | p99 지연 (가장 나쁜 topic) | 0.42 ms | 0.35 ms | 0.98 ms | 0.81 ms |
| 60 | CPU / 메모리 | 4.30 / 2.85 GB | 3.08 / 2.55 | ✗ 28 processes failed | **2.08 / 1.36** |
| 60 | 연결된 링크 | 100 % | **67 %** (also after 45 s) | ✗ | **100 %** |
| 60 | p99 지연 | **85 ms** | 2.0 ms | ✗ | 2.3 ms |
| 100 | CPU / 메모리 | **9.3 / 6.1 GB** (8 cores: saturated) | 6.6 / 4.5 | ✗ 68 processes failed | 5.1 / 2.8 |
| 100 | 연결된 링크 | 69 % | 39 % | ✗ | **100 %** |
| 100 | p99 지연 / 모두 연결까지 | 385 ms / 23 s | 318 ms / 12 s | ✗ | 82 ms / 8.4 s |
| 4 (`bigmsg`) | 1 MB 지연 p50 / p99 | **0.30 ms** / 10.8 ms | 0.30 / 10.7 | 1.18 / 3.1 | 0.81 / **2.2** |

전체 표: [results/2026-11-28-ryzen-8cores/results.md](results/2026-11-28-ryzen-8cores/results.md).

알게 된 것:

1. **~30개 프로세스까지는 넷 다 잘 된다.** CycloneDDS는 메모리를 절반쯤 쓴다. loopback 설정을 쓰면 CPU도
   절반쯤 쓰고 가장 빨리 연결된다.
2. **CycloneDDS 기본 설정은 한 컴퓨터에 프로세스 32개에서 멈춘다.** ROS 기본 config는
   `ParticipantIndex auto`와 `MaxAutoParticipantIndex 32`를 쓴다. 33번째 프로세스는 노드를 만들지 못한다. `ros2` CLI,
   rviz, rqt도 하나씩 센다. 고치는 법: `MaxAutoParticipantIndex`를 더 크게(우리는 200) 잡은 config를 쓴다. 여기의
   loopback 설정이 그것이고, 100개 프로세스에서 모든 링크가 연결된 유일한 설정이다.
3. **Fast DDS는 가파르게 커진다.** 30개에서 100개 프로세스로 가면 CPU 1.2 → 9.3 cores, 메모리 1.1 → 6.1 GB, 가장
   나쁜 p99 0.4 → 385 ms가 되고, 20 s가 지나도 링크의 31 %가 연결되지 않는다. 팀들이 겪는 "노드를 늘렸더니
   훨씬 나빠졌다"가 이것이다.
4. **`ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST`를 쓴 Fast DDS는 60개 프로세스부터 링크를 놓친다**(67 %, 45 s 뒤에도
   그대로). 아직 고치는 법을 찾지 못했다. 큰 graph에서는 `ros2 topic info -v`로 확인하기 전에는 믿지 않는다.
5. **큰 메시지:** Fast DDS(shared memory)는 1 MB를 중앙값에서 더 빨리 보내고, CycloneDDS는 꼬리가 더 짧다.
6. 가장 좋은 설정도 100개 프로세스에서 5코어를 쓴다. 프로세스 수를 줄이는 것(노드를 한 프로세스로 묶는 것)이
   또 하나의 방법이다. 여기서는 재지 않았다.

**차에 쓰는 우리 선택:** loopback 설정의 CycloneDDS([`ros2-dds-qos`](../ros2-dds-qos/SKILL.ko.md))를 쓰고, 프로세스 수는
컴퓨터가 포화하는 지점보다 한참 아래로 둔다. 자기 차에서 잰다. `CPUS`를 차에 맞추거나 차에서 직접 돌린다.

## 손실이 있는 링크에서의 QoS (WiFi와 비슷하게)

차 컨테이너가 2D scan(9 KB, 40 Hz)과 odometry(700 B, 50 Hz)를 노트북 컨테이너로 publish한다. Linux netem이 양쪽에
2 ms ± 1 ms 지연과 패킷 손실을 더한다(WiFi와 비슷하게). 두 middleware 모두 같은 패턴을 보인다. 작은 메시지에서는
CycloneDDS의 reliable 꼬리가 더 짧다(1 % 손실에서 odometry p99: 25 ms 대 137 ms).

![QoS over a lossy link](results/2026-11-28-qos-link/qos-link.png)

| 링크 | QoS | scan 도착 | scan p99 | odometry 도착 | odometry p99 |
|---|---|---|---|---|---|
| 손실 없음 | 둘 다 | 100 % | 0.1 ms | 100 % | 0.1 ms |
| 1 % loss | reliable | 99.9 % | **136-242 ms** | 100 % | 25-137 ms |
| 1 % loss | best effort | **92-93 %** | 3.1 ms | 99 % | 3.0 ms |
| 5 % loss | reliable | 95-96 % | **233-253 ms** | 100 % | 106-176 ms |
| 5 % loss | best effort | **68-69 %** | 3.1 ms | 95-96 % | 3.1 ms |

(범위 = Fast DDS와 CycloneDDS. [모든 수치](results/2026-11-28-qos-link/qos.txt))

1. **reliable은 1 % 손실을 100-250 ms 지연 spike로 바꾼다.** 잃은 패킷은 재전송을 기다리고, 그 뒤의 메시지도
   함께 기다린다. depth 10이어도 5 % 손실에서는 scan의 4-5 %가 버려진다(기다리는 동안 queue가 넘친다).
2. **best effort는 지연을 지키지만, 큰 메시지는 손실을 키운다.** 9 KB scan은 IP fragment 7개쯤이고, 하나만 잃어도
   scan 전체를 잃는다. 패킷 손실 1 % → scan 손실 7-8 %, 5 % → 31 %(1 − 0.95⁷ ≈ 30 %).
3. 그러니 **원래 센서 topic을 WiFi로 흘려보내지 않는다.** 미리 줄인 작은 데이터를 best effort로, 가장 새 것만 남기게
   보낸다(`viewer-isolation`). reliable은 드물고 작은 메시지(이벤트, 자체 timeout이 있는 명령)에만 쓴다.

실제 WiFi가 아니라 한 컴퓨터에서 netem으로 쟀다. 실제 WiFi 손실은 몰려서 오고, 그러면 reliable에 더 나쁘다.
WiFi 링크 자체(power save 켜기와 끄기)는 `wifi-low-latency`를 본다.

## 확인

`run.sh`는 마지막에 표를 낸다. 고른 설정에서, 자기 스택보다 많은 프로세스 수로 돌렸을 때 `connected`가 모든 링크여야
한다(노드 수: `ros2 node list | wc -l`, 프로세스 수: `ps -e | grep -c ros`).
