---
name: viewer-isolation
description: 레이스카의 원격 뷰어, 대시보드, 시작/정지 패널이 차의 스택을 절대 느리게 하거나 막거나 멈추지 못하게 설계할 때 쓴다. ROS는 차에만 두고, 읽기 전용 bridge가 작은 telemetry를 보내고, 뷰어마다 latest wins, 스택 프로세스는 패널과 독립, 주행은 fail-closed로 한다. WiFi로 RViz/Foxglove/웹 패널/telemetry를 붙일 때, 또는 누가 지켜보는 동안 차가 버벅일 때 쓴다.
---

# 차를 해칠 수 없는 뷰어

## 규칙

**차는 0명이 보든 1명이 보든 5명이 보든, WiFi나 노트북이나 패널이 죽든 똑같이 달려야 한다.**
아래 설계는 모두 이 규칙에서 나온다. UNICORN Racing의 Pitwall 뷰어와 Control Board가 이렇게 동작한다
(실차에서 시험했다. 주행 중에 뷰어와 패널을 SIGKILL로 죽여도 주행 명령과 pose의 주기가 그대로였다).

## 1. ROS는 차 안에 둔다

DDS는 loopback에서만 돈다(`ros2-dds-qos`). 노트북은 ROS 참여자가 아니다. 그래서 discovery 트래픽이 없고, 느린 WiFi
쪽 구독자 때문에 reliable QoS의 back-pressure가 생기지 않고, 다른 팀과 섞이지도 않는다. 네트워크에 열린 포트는 뷰어용으로
따로 만든 것뿐이다(우리 것: TCP telemetry, HTTP 패널, UDP beacon).

## 2. 링크에 맞춘 bridge

차 위의 노드 하나가 뷰어에 필요한 것만 (best effort로) 구독하고, 작게 줄인 스트림을 보낸다.

- **골라서 줄인다**: pose와 속도는 float로, scan은 몇백 개 거리값으로 줄여 mm 단위(`u16`)로, 지도는 한 번만
  (run-length encoding으로) 보내고 바뀔 때만 다시 보낸다. 우리 것은 레이스 화면 전체에 ~4-16 kB/s다. 같은 데이터를
  raw ROS 메시지로 보내면 수백 kB/s다.
- **메시지 종류마다 주기를 제한한다**(차 상태 50 Hz, 스택 상태 10 Hz, scan 5 Hz).
- **뷰어마다 latest wins**: 뷰어마다 종류별 칸이 하나씩 있다. 느린 뷰어는 더 적지만 더 새로운 프레임을 받고, bridge는
  그 뷰어 때문에 큐를 쌓거나 막히지 않는다. publisher가 소켓을 기다리게 두지 않는다.
- **ROS 쪽은 읽기 전용이다.** 뷰어가 무언가를 명령해야 한다면(initial pose, 시작/정지), 명령마다 명시적이고 (token으로)
  인증된 동작으로 만든다. 위험할 때(예: 차가 움직이는 중)는 거부하고, publisher는 그 명령이 켜져 있을 때만 만든다.
- 일이 다르면 링크도 나눈다. telemetry와 control panel을 다른 연결로 두면, 패널의 큰 요청이 telemetry를 늦추지 않는다.
- 링크 상태(RTT, 프레임 나이, drop)는 뷰어 쪽에서 재서 보여 준다. 차 쪽에 측정용 트래픽을 더하지 않는다.

그래도 Foxglove/RViz를 쓴다면, 차에서 `foxglove_bridge`를 토픽 whitelist와 throttle한 토픽으로 돌린다. point cloud는
절대 원래 주기로 보내지 않고, 차 자신의 DDS는 loopback에 둔다.

## 3. 스택은 패널에 기대지 않는다

스택의 일부를 켜고 끄는 패널이라면 이렇게 한다.

- 모듈마다 **자기 session과 process group**(`setsid`)에서 돌리고, 출력은 pipe가 아니라 **log 파일**로 보낸다.
  그래야 패널이 죽어도 아무것도 SIGHUP이나 SIGPIPE를 받지 않는다.
- **모듈마다 state 파일**(process group, 시작 시각, 명령)을 두면, 다시 켜진 패널이 돌고 있는 모듈을 넘겨받을 수 있다.
- 정지는 그룹에 SIGINT, 그다음 SIGTERM, 그다음 SIGKILL을 timeout을 두고 보낸다.
- 패널은 스택에 잠깐 들어와 있는 손님일 뿐이다(예: 오래 떠 있는 스택 컨테이너에 `docker exec`로 들어간다). 패널을 죽여도 바뀌는 것이 없다.
- 패널은 스스로 아무것도 publish하지 않는다. 사람이 버튼을 누를 때만 보낸다.

## 4. 차 안에서 fail closed

링크가 끊겼을 때 차를 멈추려고 노트북의 메시지가 필요하면 안 된다. 차 자신의 drive gate가 입력이 오래되면 명령을 0으로
만든다(deadman 버튼을 놓음, 명령이 ~0.2-0.5 s보다 오래됨, 센서 값이 오래됨). 모터 컨트롤러에도 자체 timeout이 있다
(`vesc-setup`). 뷰어의 "stop" 버튼은 편의 기능일 뿐, 안전 장치가 아니다.

## 5. 주소 없이 차 찾기

인터페이스마다 2 s에 한 번 작은 UDP broadcast(차 이름, 포트, sim/real)를 보내면, 뷰어가 차 목록을 보여 주고 이름으로
연결할 수 있다. 팀 라우터에서도, 차의 hotspot에서도, 유선 연결에서도 된다. 읽기 전용이고 보내고 잊는 방식이다.

## 확인

- 스택이 도는 중에 뷰어와 패널을 죽인다(`kill -9`). 차에서 주행 명령과 pose의 `ros2 topic hz`가 변하지 않는다.
- 노트북의 WiFi를 끊는다. 차는 상태를 유지하고, 뷰어는 "offline"을 보여 주다가 스스로 다시 연결한다.
- 뷰어 3개를 붙인 채 bridge의 CPU를 본다. 코어 하나의 몇 %다.
- 노트북에서(같은 domain으로) `ros2 topic list`를 하면 아무것도 안 나온다. ROS가 차 밖으로 나가지 않았다.
