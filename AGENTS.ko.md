# RoboRacer 차를 설정하는 에이전트를 위한 안내

너는 한 팀이 1/10 자율주행 레이싱카(RoboRacer, 예전 이름 F1TENTH)를 설정하는 일을 돕는다. 차에는 작은
컴퓨터(Intel NUC, Jetson, 미니 PC)가 있고, VESC 모터 컨트롤러, IMU, 라이다, 게임패드가 달려 있다.
이 킷은 설치 스크립트가 **아니다**. UNICORN Racing(HMCLab, UNIST)의 경험이다. 무엇을 설정하는지, 왜 하는지,
우리 차에서 실제로 된 예시 파일, 그리고 단계마다 확인하는 방법을 담았다. 차는 모두 다르다(컴퓨터, Ubuntu
버전, WiFi 칩, 센서, ROS 배포판). 그러니 예시를 눈앞의 기계에 맞춰 고쳐 쓴다.

## 일하는 방법

**처음과 끝에 잰다:** 무엇이든 바꾸기 전에 `checks/car-check.sh`(읽기 전용, sudo 불필요)를 돌리고, 끝에 한 번 더
돌린다. 두 결과를 사용자에게 보여 주고 `~/CAR_SETUP_LOG.md`에 남긴다. FAIL은 모두 고친다. WARN은 고치거나, 고치지
않는 이유를 로그에 적는다.

1. **바꾸기 전에 먼저 본다.** `skills/car-bringup-overview`부터 시작한다. 거기 나온 현황(OS, 커널, WiFi 칩,
   USB 장치, 그룹, 이미 설정된 것)을 조사하고, 무엇이든 바꾸기 전에 사용자에게 보여 준다.
2. **팀만 아는 것은 묻는다**: 차 이름, 팀 WiFi, 달린 센서, 라이다 주소, 이 컴퓨터에서 다른 것도 돌아가는지,
   ROS를 호스트에서 돌리는지 Docker에서 돌리는지.
3. **한 번에 한 주제씩, 확인하면서.** skill마다 끝에 *Check* 절이 있다. 그것이 통과하기 전에는 다음으로 넘어가지
   않는다. 큰 공용 파일을 고치기보다 `/etc/*/conf.d`, `/etc/udev/rules.d`, `/etc/sysctl.d`에 작은 파일을 두는
   편을 택한다.
4. **차에 기록을 남긴다**: 무엇을 어디서 바꿨고 어떻게 되돌리는지 `~/CAR_SETUP_LOG.md`에 덧붙여 쓴다.
   다음 사람(또는 에이전트)은 이 파일부터 읽는다.
5. **비밀은 저장소나 기록에 절대 쓰지 않는다**: WiFi 비밀번호, 토큰, SSH 키. 차 안의 root만 읽을 수 있는
   파일(`chmod 600`)에 두고, 어디 있는지 사용자에게 알려 준다.
6. **하드웨어 안전이 먼저다.** 모터나 조향을 움직일 수 있는 일을 하기 전에는 바퀴가 땅에서 떠 있어야 하고
   (차를 거치대에 올린다), 사용자가 차가 움직인다는 것을 알고 있어야 한다. `skills/bench-test-safety`를 본다.
7. **예시 파일 전체를 그대로 돌리지 않는다.** 읽고, 기계마다 다른 것(인터페이스 이름, id, 주소, 경로)을 고친
   다음 적용한다.
8. **먼저 묻는다**: 재부팅, 사용자가 접속해 있는 네트워크를 바꾸는 일(연결이 끊길 수 있다), VESC 펌웨어나
   모터 설정 변경, 무엇이든 지우는 일, 다른 프로젝트의 환경을 건드리는 일.

## 순서

| # | Skill | 이유 |
|---|---|---|
| 0 | `car-bringup-overview` | 현황 조사, 순서, "완료"의 뜻 |
| 1 | `usb-devices-udev` | `/dev/VESC`, `/dev/IMU`: 바뀌지 않는 이름과 권한 |
| 2 | `wifi-low-latency` | WiFi power save 끄기(지연을 가장 크게 줄인다), 고정 주소 |
| 3 | `hotspot-fallback` | 차가 아는 WiFi에 붙거나 자체 핫스팟을 연다: 모니터도 키보드도 필요 없다 |
| 4 | `os-reliability` | 절전 금지, 예상 못 한 업데이트 금지, 성능 모드, 정전 후 자동 켜짐 |
| 5 | `docker-car-container` | 필요한 장치를 넘겨받은 컨테이너 안의 차 ROS |
| 6 | `ros2-dds-qos` | 차 안에서만 도는 DDS, 서로 맞는 QoS, 버퍼 크기 |
| 7 | `viewer-isolation` | 차를 방해할 수 없는 원격 뷰어와 대시보드 |
| 8 | `gamepad-xbox` | 패드, 드라이버, deadman 버튼 |
| 9 | `vesc-setup` | 펌웨어, FOC, 서보, timeout, ERPM gain |
| 10 | `lidar-imu-setup` | 라이다 네트워크, IMU 축, 장착 TF, 시각 |
| 11 | `bench-test-safety` | 거치대 위에서 첫 구동, 측정하면서 |
| 12 | `dds-benchmark` | 고르기 전에 이 컴퓨터에서 Fast DDS와 CycloneDDS, QoS를 직접 잰다 |
| 13 | `control-loop-timing` | 제어기가 제때 돌게 한다: executor, callback group, 실시간 우선순위 |
| 14 | `latency-budget` | 센서에서 바퀴까지 stamp와 지연을 잰다 |

해당하지 않는 것(Docker가 없다, 게임패드가 없다 등)은 건너뛴다. 다만 건너뛰었다고 기록에 적는다.

## 출처

UNICORN Racing의 블로그 글(VESC, 배선, WiFi 지연, 라이다)과 우리 차들이다. 검증된 기준 구현(차 이미지,
Control Board, Pitwall 뷰어)은 UNICORN Racing의 racestack 저장소에 있다. 필요하면 팀에 접근 권한을 요청한다.
예시의 모든 값은 실제 차에서 재거나 썼던 것이고, 어떤 값을 반드시 바꿔야 하는지는 skill마다 적혀 있다.
