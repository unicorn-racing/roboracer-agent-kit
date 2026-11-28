---
name: ros2-dds-qos
description: 레이스카의 ROS 2 네트워크와 QoS를 다룬다. DDS를 차 안(loopback)에 두거나, 고유 domain과 unicast peer로 WiFi에서 안전하게 나누고, DDS용 커널 버퍼를 잡고, 서로 맞는 QoS(센서는 best effort, 지도와 static TF는 transient local, 명령은 depth 1과 timeout)를 쓰고, "데이터가 없다"와 지연을 디버깅한다. topic이 안 오거나, 늦게 오거나, 다른 팀 topic이 보이거나, WiFi가 ROS 트래픽에 막힐 때 쓴다.
---

# ROS 2: DDS 범위, 버퍼, QoS

## 1. DDS 트래픽이 갈 곳을 정한다

**권장: ROS는 차 안에만 둔다.** 차의 모든 노드는 loopback으로 이야기하고, 노트북은 용도에 맞게 만든 bridge
(`viewer-isolation`)로 데이터를 받는다. 그러면 WiFi에는 모든 scan과 point cloud 대신 몇 kB/s만 흐르고, 다른 팀의
ROS graph가 우리 graph에 닿을 수 없다.

- CycloneDDS loopback만: [examples/cyclonedds-local.xml](examples/cyclonedds-local.xml),
  차의 **모든** 노드(와 `ros2` CLI)에 `export CYCLONEDDS_URI=file:///path/cyclonedds-local.xml`.
- 또는 Jazzy 이후: `export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST` (Humble: `ROS_LOCALHOST_ONLY=1`).
- 같은 WiFi, 같은 domain의 다른 컴퓨터에서 확인한다: `ros2 topic list`에 차의 topic이 하나도 없어야 한다.
  더 확실한 시험: 노트북에서 시험용 topic을 publish하고 차에서도 보이지 않는지 확인한다.

**WiFi로 ROS를 나눈다면** (노트북 RViz를 차의 graph에 붙일 때):

- **차마다 고유한 `ROS_DOMAIN_ID`** (Linux에서는 0-101이 안전하다). 대회에서는 차 수십 대가 WiFi 하나를 나눠
  쓴다. 기본 domain 0에 multicast discovery를 쓰면 팀들의 topic이 섞인다.
- WiFi에서 multicast는 느리고 자주 걸러진다. 끄고 peer를 적어 준다([examples/cyclonedds-peers.xml](examples/cyclonedds-peers.xml)).
- `PointCloud2`나 원래 주기의 이미지를 WiFi로 절대 보내지 않는다. 주기를 줄인다(`ros2 run topic_tools throttle messages /scan 5 /scan_slow`).
- 함께 쓰는 config에 WiFi 인터페이스 이름(`wlp9s0`)을 박아 넣지 않는다. 주소를 쓰거나 CycloneDDS가 고르게 둔다.

**어떤 middleware를 쓸까.** [`dds-benchmark`](../dds-benchmark/SKILL.ko.md)에서 10~100개 프로세스로 쟀다.
loopback 설정의 CycloneDDS는 Fast DDS(Jazzy 기본값)의 절반 메모리를 썼고, 100개 프로세스에서도 모두 연결됐다. 같은 조건에서
Fast DDS는 9코어와 6 GB를 쓰고 p99가 385 ms였다. **CycloneDDS 기본 설정은 한 컴퓨터에 ROS 프로세스를 32개까지만 허용한다**
(`MaxAutoParticipantIndex 32`. 33번째는 노드를 만들지 못한다. `ros2` CLI와 rviz도 하나씩 차지한다). loopback 설정은 이것을
200으로 늘린다. 노트북을 포함해 모든 곳에서 `export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp`를 쓴다.

## 2. DDS용 커널 버퍼

Ubuntu의 기본 socket buffer(~208 kB)는 CycloneDDS가 요청하는 것보다 작아서 큰 메시지가 떨어진다.
[examples/60-ros2-dds.conf](examples/60-ros2-dds.conf) → `/etc/sysctl.d/`, `sudo sysctl --system`:

```
net.core.rmem_max=2147483647
net.core.wmem_max=2147483647
net.ipv4.ipfrag_time=3
net.ipv4.ipfrag_high_thresh=134217728
```

(마지막 두 줄: 다 모이지 않은 조각난 UDP 메시지를 메모리를 채우게 두지 않고 빨리 버린다. ROS 2 DDS tuning
guide에서 가져왔다.) 파일은 `/etc/sysctl.conf`에 덧붙이지 말고 `/etc/sysctl.d/`에 둔다. 그래야 찾아서 지울 수 있다.

CycloneDDS config에서는 `<SocketReceiveBufferSize max="10MB"/>`로 버퍼를 요청한다. **`min="10MB"`는 안 된다.**
`min`을 쓰면 `rmem_max`가 더 작은 기계에서 모든 노드가 시작하지 못한다("error creating node: error not set").
`rmem_max` = 4 MB에서 재현했다.

## 3. 서로 맞는 QoS

| 데이터 | Publisher QoS (보통) | Subscribe 설정 | 이유 |
|---|---|---|---|
| lidar, IMU, camera, odometry stream | best effort (`SensorDataQoS`) | **best effort**, depth 1-5 | reliable subscriber는 best-effort publisher와 맞지 **않는다**: 데이터가 아예 없다 |
| `/map`, `/tf_static`, `robot_description` | reliable + **transient local** | reliable + **transient local**, depth 1 | latched: 나중에 시작한 노드도 마지막 메시지를 받는다 |
| 주행 명령 (`ackermann_cmd`) | reliable 또는 best effort, **depth 1** | depth 1 | 오래된 명령을 쌓아 두지 않는다. 받는 쪽이 낡은 명령을 timeout으로 버린다 |
| event, 상태 문자열 | reliable, depth 10-50 | reliable | 드물고 꼭 도착해야 한다 |

- 안 맞을 때 증상: 한 프로세스에서는 `ros2 topic hz`에 아무것도 없는데 다른 프로세스는 데이터를 본다. 로그에
  "incompatible QoS" 경고가 뜬다. `ros2 topic info -v /scan`은 모든 publisher와 subscriber의 QoS를 보여 준다.
- RViz: `/scan` display의 Reliability를 **Best Effort**로 두지 않으면 아무것도 안 보인다. `/map`은 Durability를
  **Transient Local**로 둔다.
- CLI: `ros2 topic echo /scan --qos-reliability best_effort`. latched topic에는 `--qos-durability transient_local`.
- **안전 timeout은 QoS에 맡기지 말고 직접 구현한다.** 주행 명령은 모터를 구동하는 노드에서 steady clock 기준 도착 시각으로
  만료돼야 한다(0.2-0.5 s 동안 명령이 없으면 → 0). 명령을 살려 두거나 끊는 데 메시지 stamp와 `use_sim_time`은
  믿을 수 없다.
- reliable + 큰 메시지 + 손실 많은 WiFi = 재전송과 늘어나는 지연. stream은 best effort로 한다.
- reliable topic의 깊은 queue(`keep_last(100)`)는 subscriber가 느릴 때 지연을 더한다. 실시간인 것은 작은 depth를 쓴다.

코드: [examples/qos_examples.py](examples/qos_examples.py) (rclpy). 같은 이름이 rclcpp에도 있다
(`rclcpp::SensorDataQoS()`, `rclcpp::QoS(1).transient_local()`).

## 4. Time stamp

메시지에는 측정한 시각을 찍는다. 센서마다 규칙을 알아 둔다. Livox Mid-360 frame은 100 ms 누적의 **시작** 시각으로
찍힌다(그래서 SLAM 노드는 모든 scan을 "100 ms 늦게" 본다). 어떤 lidar 드라이버는 도착한 시각으로 찍는다.
차이를 재고(`lidar-imu-setup` 참고) 한 곳에서 보정한다.

## 5. 디버그 도구

```bash
ros2 doctor --report | head -40                 # middleware, domain, network interfaces
ros2 topic info -v <topic>                       # who publishes, who subscribes, with which QoS
ros2 topic hz <topic>; ros2 topic bw <topic>     # rate and bandwidth
ros2 topic delay <topic>                         # now - header.stamp (needs synced clocks)
echo $RMW_IMPLEMENTATION $ROS_DOMAIN_ID $CYCLONEDDS_URI $ROS_AUTOMATIC_DISCOVERY_RANGE
```
topic이 하나도 안 보이는 노드는 대개 다른 노드와 `ROS_DOMAIN_ID`, `RMW_IMPLEMENTATION`, DDS config가 다르다.
모든 터미널, 컨테이너, launch 파일에서 이 값들을 찍어 본다.
