# RoboRacer agent kit

**[English](README.md)**

1/10 자율주행 레이싱카(RoboRacer / F1TENTH) 설정 노하우다. **여러분의 AI 에이전트**(Claude Code, Codex, Cursor 등)가
읽고 여러분의 차에 적용하도록 썼다. UNICORN Racing(HMCLab, UNIST)이 만들었다.

예전에는 모든 것을 설치하는 스크립트 하나를 나눠 줬다. 그런데 거의 모든 차에서 깨졌다. Ubuntu 버전, WiFi 칩,
인터페이스 이름, 센서, ROS 버전이 차마다 달랐기 때문이다. 그래서 이 킷은 스크립트 대신 **지식**을 담는다. 무엇을
설정하는지, 왜 하는지, 우리 차에서 실제로 된 예시, 그리고 확인하는 방법이다. 이것을 여러분의 기계에 맞추는 일은
에이전트가 한다.

## 사용법

에이전트에게 이 저장소를 주고 이렇게 말한다:

> `AGENTS.md`(한국어판은 `AGENTS.ko.md`)를 읽고 이 킷으로 이 차를 설정해 줘. 먼저 현황을 조사하고, 무언가 바꾸기 전에 나에게 물어봐.

`skills/`의 폴더 하나가 주제 하나다. 각 폴더에는 `SKILL.md`(영어), `SKILL.ko.md`(한국어), `examples/`가 있다.
이 폴더들은 [Claude Code skills](https://docs.claude.com/en/docs/claude-code/skills)이기도 하다. 하나를
`~/.claude/skills/`(또는 프로젝트의 `.claude/skills/`)에 복사하면 그 주제가 나올 때 에이전트가 불러온다.

| Skill | 얻는 것 |
|---|---|
| [car-bringup-overview](skills/car-bringup-overview/SKILL.ko.md) | 차 현황 조사, 작업 순서, 완료의 기준 |
| [usb-devices-udev](skills/usb-devices-udev/SKILL.ko.md) | 절대 뒤바뀌지 않는 `/dev/VESC`, `/dev/IMU`, `chmod` 없는 권한 설정 |
| [wifi-low-latency](skills/wifi-low-latency/SKILL.ko.md) | WiFi power save 끄기(ping 최대 39 ms → 3 ms), 고정 주소, 센서 연결 |
| [hotspot-fallback](skills/hotspot-fallback/SKILL.ko.md) | 아는 WiFi에 붙고, 없으면 차의 자체 핫스팟: 모니터 없이 어디서나 접속 |
| [os-reliability](skills/os-reliability/SKILL.ko.md) | 절전 금지, 성능 모드, USB autosuspend 끄기, 업데이트 정책, 로그, SSH |
| [docker-car-container](skills/docker-car-container/SKILL.ko.md) | 시리얼 포트, 게임패드, hot-plug가 되는 컨테이너 안의 ROS |
| [ros2-dds-qos](skills/ros2-dds-qos/SKILL.ko.md) | 차 안에서만 도는 DDS, 서로 맞는 QoS, 버퍼, 대회장에서의 domain id |
| [viewer-isolation](skills/viewer-isolation/SKILL.ko.md) | 차를 느리게 하거나 멈출 수 없는 대시보드와 뷰어 |
| [gamepad-xbox](skills/gamepad-xbox/SKILL.ko.md) | Xbox 무선 패드 드라이버, `joy_node`, deadman 버튼 |
| [vesc-setup](skills/vesc-setup/SKILL.ko.md) | 펌웨어 6.05, 쓰기 전에 읽기, FOC, 서보, timeout, ERPM gain |
| [lidar-imu-setup](skills/lidar-imu-setup/SKILL.ko.md) | 라이다 네트워크, 수평 맞추기, IMU 축, 장착 TF, 스캔 시각 |
| [bench-test-safety](skills/bench-test-safety/SKILL.ko.md) | 거치대 위에서 첫 구동, 측정 항목: 지연, 상승, timeout, gate |

## 기여

더 나은 설정이나 새로운 함정을 찾았다면 해당 skill에 pull request를 연다(가능하면 두 언어 모두). 무엇을 쟀는지,
어떤 하드웨어에서 쟀는지 함께 적는다. 라이선스: MIT.
