---
name: bench-test-safety
description: 레이스카를 처음 움직일 때 안전하게, 재면서 하는 법이다. 차를 스탠드에 올리고, 늘 정지로 끝나는 조향·바퀴 시험, 속도 step 응답(지연, rise time, 정상상태 오차), 명령이 끊길 때의 동작(VESC timeout), deadman 없이 drive gate가 명령을 막는지를 본다. 첫 주행 전, VESC/드라이버/gate를 바꾼 뒤, 충돌 뒤에 쓴다.
---

# 벤치 시험 (바퀴를 땅에서 띄우고)

## 무엇이든 움직이기 전에

- 차는 스탠드 위에 있고, 구동 바퀴는 자유롭게 돌고, 바퀴에 닿는 것이 없다. 사용자에게 차가 움직인다고 알린다.
- 멈추는 법을 안다. 배터리 커넥터가 손 닿는 곳에 있고, drive gate의 deadman은 놓여 있다.
- 시험 명령은 모두 **명시적인 0**으로 끝낸다(~0.5 s 동안 0을 보낸다). "publisher가 멈췄으니까"에 기대지 않는다.
- 느리게(≤ 1 m/s), 짧게(≤ 2 s) 시작한다.

## 시험 ([examples/bench_test.py](examples/bench_test.py), rclpy. `ERPM_GAIN`을 자기 차의 gain으로 설정한다)

| 시험 | 명령 | 통과 |
|---|---|---|
| `steer` | 왼쪽 / 가운데 / 오른쪽(`steering_angle` ±0.15 rad, 속도 0, 각 1 s) | 바퀴가 맞는 방향으로 돈다. `/vesc/commands/servo/position` = offset ± gain·angle |
| `step` | 0.5 → 1.0 → 0 m/s, 각 2 s, `/vesc/ackermann_cmd`에 직접(gate는 멈춤) | 속도가 목표에 닿는다. 진동이 없다. 멈춘다 |
| `timeout` | 0.5 m/s, 그다음 침묵(0 없음) | VESC timeout 안에 바퀴가 스스로 멈춘다 |
| `gate` | gate 실행 중, deadman 놓음. gate 입력에 0.5 m/s | gate 출력이 0으로 유지된다. 바퀴가 움직이지 않는다 |

우리 차의 결과(VESC 6.05, 1/10, 스탠드 위): 명령 뒤 첫 움직임 **24-64 ms**, 10-90 % rise **60-80 ms**, 정상상태 오차
**≤ 0.02 m/s**. 자유롭게 도는 바퀴를 0으로 브레이크할 때 잠깐 뒤로 도는 dip이 있다(-0.03 ~ -0.28 m/s, ~0.1 s)
(속도 제어기의 overshoot이다. 땅 위에서는 부하 때문에 안 보인다). Timeout: VESC 기본 1000 ms timeout에서 마지막 명령 뒤
**1.29 s**에 바퀴가 멈췄다. ~300 ms를 권한다(`vesc-setup`). deadman 없는 gate: 2 s 동안 출력 126개, 모두 0.

## 스탠드 다음, 땅 위에서

1. Manual(deadman 누름, 패드): 걷는 속도로 직진, 그다음 회전. `/vesc/odom` 속도를 실제와 비교한다.
2. 속도 상한(예: 1-2 m/s)을 둔 autonomous, 사람이 deadman을 누르고 있는다.
3. 속도를 단계적으로 올린다. 뷰어에서 주행 명령 주기와 gate 상태를 본다(`viewer-isolation`).

## 기록

`~/CAR_SETUP_LOG.md`에 날짜, 펌웨어, gain, 위 네 결과를 덧붙인다. 다음 변경은 이것과 비교한다.
