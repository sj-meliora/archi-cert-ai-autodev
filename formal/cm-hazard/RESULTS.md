# CM hazard 처리 모델: 결과

실행일: 2026-12-05. TLC 2.19 (`tla2tools.jar` 1.7.4), worker 4개.

## 요약

| 구성 | 범위 | 결과 | 탐색한 상태 수 | 시간 |
|---|---|---|---|---|
| C1 (CMCore 1개) | LPN 2, write 3, read 1 | 조건이 모두 지켜진다 | 397,649 | 5초 |
| C1 (CMCore 1개) | LPN 1, write 4, read 2 | 조건이 모두 지켜진다 | 8,617,051 | 71초 |
| C3 (2개, LPN 기준 분배) | LPN 2, write 3, read 1 | 조건이 모두 지켜진다 | 400,025 | 6초 |
| C3 (2개, LPN 기준 분배) | LPN 2, write 4, read 1 | 조건이 모두 지켜진다 | 17,820,275 | 160초 |
| C2 (2개, LPN 무관 분배) | LPN 2, write 3, read 1 | **최신 데이터 읽기가 깨진다** (반례 1) | 5단계 만에 발견 | 1초 |
| C2 (2개, LPN 무관 분배) | LPN 2, write 3, read 0 | **최종 저장이 깨진다** (반례 2) | 14단계 만에 발견 | 2초 |
| C1-nodep (선행 조건을 물려받지 않음) | LPN 1, write 3, read 0 | **최종 저장이 깨진다** (반례 3) | 14단계 만에 발견 | 1초 |

이미 알고 있는 문제(archi-cert ftl-003)가 C2에서 반례로 재현되었다. 종료 기준을 충족한다.

"조건이 지켜진다"는 위 범위 안의 모든 실행 순서에서 지켜진다는 뜻이다. 범위 밖(더 많은 명령, 더 많은 LPN)과 모델의 가정(`README.md`)이 틀린 경우에 대해서는 아무것도 말하지 않는다.

## 반례 1: 오래된 데이터를 읽는다 (C2)

archi-cert ftl-003이 말한 상황과 같다. RAW의 source에 대한 WAW 처리가 다른 코어에서 아직 끝나지 않았는데, RAW가 먼저 처리된다.

| 순서 | 일어난 일 | 상태 |
|---|---|---|
| 1 | write 1: LPN 1의 뒤 절반. miss | entry 1이 LW로 넘어간다 |
| 2 | write 2: LPN 1의 앞 절반. entry 1에 partial hit | WAW 통지(source 1, dest 2)가 **코어 1**로 간다 |
| 3 | read: LPN 1. entry 2에 hit | RAW 통지(source 2)가 **코어 2**로 간다. 기대하는 값은 (앞: write 2, 뒤: write 1)이다 |
| 4 | 코어 2가 RAW 통지를 꺼낸다 | 코어 1은 아직 WAW 통지를 처리하지 않았다 |
| 5 | 코어 2가 RAW를 처리한다 | entry 2는 아직 merge되지 않아 앞 절반만 가지고 있다. 뒤 절반은 NAND에서 읽는데, write 1은 아직 NAND에 없다 |

결과: read가 (앞: write 2, 뒤: 초기값)을 돌려준다. write 1의 데이터가 빠졌다.

CMCore가 하나이면 두 통지가 같은 queue에 순서대로 들어가므로, WAW의 merge가 끝난 뒤에 RAW가 처리된다.

## 반례 2: 데이터가 유실된다 (C2)

partial hit이 연달아 났을 때, 두 코어가 같은 entry를 동시에 다룬다.

| 순서 | 일어난 일 | 상태 |
|---|---|---|
| 1 | write 1: LPN 1의 뒤 절반. miss | entry 1 |
| 2 | write 2: LPN 1의 앞 절반. entry 1에 partial hit | WAW 통지(1 → 2)가 코어 1로 간다 |
| 3 | write 3: LPN 1의 앞 절반. entry 2에 partial hit | WAW 통지(2 → 3)가 코어 2로 간다 |
| 4 | 코어 1: entry 1을 취소하고 CDMA에 merge(1 → 2)를 요청한다 | 결과를 기다린다 |
| 5 | 코어 2: entry 2를 취소하고 CDMA에 merge(2 → 3)를 요청한다 | entry 2에는 아직 entry 1의 데이터가 합쳐지지 않았다 |
| 6 | 코어 2의 merge가 끝난다 | entry 3은 앞 절반(write 3)만 가진다 |
| 7 | entry 3이 program된다 | NAND: (앞: write 3, 뒤: 초기값) |
| 8 | 코어 1의 merge가 끝난다 | entry 2에 write 1의 데이터가 합쳐지지만, entry 2는 이미 취소되었다 |

결과: write 1의 뒤 절반이 어느 entry에도 남지 않고 사라진다. NAND에는 초기값이 남는다.

## 반례 3: 오래된 데이터가 최신 데이터를 덮어쓴다 (C1-nodep)

CMCore가 하나여도, 선행 조건을 물려받는 규칙(가정 G)이 없으면 깨진다. 이 반례는 실제 FW의 문제가 아니라, 모델 작성자가 세운 처리 규칙에서 한 줄을 뺐을 때 생기는 문제다. 도구가 알려지지 않은 종류의 순서 문제도 찾아낸다는 것을 보여 준다.

| 순서 | 일어난 일 | 상태 |
|---|---|---|
| 1 | write 1: 앞 절반. miss | entry 1의 program이 시작된다 |
| 2 | write 2: 앞 절반. 쓰이는 중인 entry 1에 hit | entry 2는 entry 1이 끝나기를 기다린다 |
| 3 | write 3: 전체. 아직 안 쓰인 entry 2에 full hit | entry 2를 취소하고 entry 3을 진행시킨다. entry 3은 아무것도 기다리지 않는다 |
| 4 | entry 3의 program이 먼저 끝난다 | NAND: write 3 |
| 5 | entry 1의 program이 나중에 끝난다 | NAND: (앞: write 1, 뒤: 초기값) |

결과: 가장 오래된 write 1이 최종 데이터로 남는다. entry 2가 entry 1을 기다리던 조건을 entry 3이 물려받아야 한다.

## 이 결과가 말하는 것과 말하지 않는 것

- 말하는 것: 정형 검증으로 hazard 처리의 순서 문제를 구현 없이 찾아낼 수 있다. 반례는 5~14단계의 짧은 실행 순서로 나오며, 그대로 시뮬레이터의 테스트 시나리오로 쓸 수 있다.
- 말하지 않는 것: 실제 FW가 맞다는 것. 모델의 처리 규칙에는 모델 작성자의 가정이 들어 있다(`README.md`의 가정 D~I). 특히 가정 F(통지를 하나씩 끝까지 처리)는 실제 CMCore의 big loop와 다르므로, C1의 결과를 현재 구조의 검증으로 읽으면 안 된다.

## 다음 단계의 후보

- 가정 D, F, H, I를 조사 결과(archi-cert Q-012, Q-023)로 바꾼다.
- CMCore가 CDMA를 기다리는 동안 다른 통지를 처리하는 모델로 바꾼다. 이때 PartialWriteQueue가 필요한 이유가 드러날 것으로 예상한다.
- archi-cert D-002의 hazard 처리 설계안(구간별 lock, 의존성 체인, HW 판정 유닛)을 C2 위에 적용해 조건이 회복되는지 확인한다.
