# CM hazard 처리 모델

CM의 hazard 처리(WAW, RAW)를 TLA+로 적은 설계 수준의 모델이다. `PROJECT-REQUIREMENTS.md` REQ-1의 첫 적용 대상이다.

- 도메인 사실의 근거는 `sj-meliora/archi-cert`의 `kb/` 카드다. 이 문서는 카드 id만 인용한다.
- 결과는 [`RESULTS.md`](RESULTS.md)에 있다.

## 목적

이미 알고 있는 문제를 도구가 반례로 찾아내는지 확인한다. 문제는 "CMCore가 두 개일 때 LPN과 무관하게 처리하면 hazard hit이 누락될 수 있다"(ftl-003)이다.

## 구성 요소

| 구성 요소 | 모델에서의 동작 | 근거 |
|---|---|---|
| 호스트, NVMe IP | 4KB 단위의 write와 read를 내보낸다 | hw-006 |
| CM HW IP | 조회와 cache entry 추가를 한 단계로 수행한다. miss이면 LW·LR로 넘기고, hit이면 source·dest entry id를 CMCore의 queue에 넣는다. 끝난 entry를 hash table에서 지운다 | ftl-005, ftl-007, ftl-008 |
| CMCore | queue에서 hit 통지를 꺼내 처리한다 | ftl-006, ftl-007 |
| CDMA | partial hit의 merge 결과를 나중에 돌려준다 | hw-008 |
| LW, NAND | cache entry를 program하고 완료를 알린다 | ftl-005 |
| LR | miss인 read를 NAND에서 읽는다 | ftl-005 |

cache entry의 상태는 다음과 같다.

| 모델의 상태 | 의미 |
|---|---|
| `NotStarted` | 아직 안 쓰임. `rel`이 거짓이면 CMCore의 처리를 기다리는 중이다 |
| `Programming` | 쓰이는 중 |
| `Written` | 쓰기 완료 |
| `Cancelled` | 새 write에 덮여서 program하지 않기로 함 |
| `Deleted` | hash table에서 지워지고 buffer가 회수됨 |

## 크기를 줄인 방법

- 4KB를 sector 2개(앞 절반, 뒤 절반)로 줄였다. full hit과 partial hit을 구분할 수 있다.
- LPN은 1~2개, write는 3~4개, read는 0~2개다.
- write의 값은 그 write가 받아들여진 순번이다. 값이 클수록 나중의 데이터다.

## CMCore의 WAW 처리 규칙

source의 상태와 hit의 범위에 따라 다음과 같이 처리한다. (ftl-006)

| source의 상태 | hit의 범위 | 처리 |
|---|---|---|
| 아직 안 쓰임 | full | source를 취소하고 dest를 진행시킨다 |
| 아직 안 쓰임 | partial | source를 취소하고, CDMA로 source의 유효한 부분과 dest를 합친 뒤 dest를 진행시킨다 |
| 쓰이는 중 | 무관 | dest의 program을 source의 program이 끝난 뒤로 미룬다 |
| 쓰기 완료 | 무관 | dest를 그대로 진행시킨다 |

source를 취소할 때 source가 다른 entry의 program을 기다리고 있었다면, dest가 그 선행 조건을 물려받는다(`InheritDep`).

## 확인하는 조건

| 조건 | 내용 | 모델에서 |
|---|---|---|
| 최신 데이터 읽기 | read는 sector마다, 자신보다 먼저 받아들여진 write의 값보다 오래된 값을 돌려주지 않는다 | `ReadOK` |
| 최종 저장 | 모든 처리가 끝나면 NAND의 각 sector에는 가장 나중에 받아들여진 write의 값이 있다 | `FinalOK` |
| entry 회수, 데드락 없음 | 회수되지 않은 entry나 끝나지 않은 명령이 남은 채 멈추지 않는다 | TLC의 데드락 검사 |

"최신 데이터 읽기"는 read보다 나중에 받아들여진 write의 값을 돌려주는 것을 허용한다. 동시에 진행 중인 명령 사이의 순서까지는 요구하지 않는다.

## 구성

| 구성 | CMCore | hit 통지의 분배 | 설정 파일 |
|---|---|---|---|
| C1 | 1개 (현재 구조) | - | `C1.cfg`, `C1-big.cfg` |
| C2 | 2개 | LPN과 무관하게 나눈다. 추가 보호는 없다 | `C2.cfg`, `C2-final.cfg` |
| C3 | 2개 | LPN 기준으로 나눈다 | `C3.cfg`, `C3-big.cfg` |
| C1-nodep | 1개 | 선행 조건을 물려받지 않는다 | `C1-nodep.cfg` |

## 가정

KB에 없어서 모델을 만들기 위해 채운 부분이다. 가정이 틀리면 모델을 고쳐야 한다.

| 가정 | 내용 | 상태 |
|---|---|---|
| A | CMCore가 두 개일 때 CM HW IP와 hash table은 하나이고, hit 통지가 두 CMCore로 나뉘어 간다 | ftl-009 (사용자가 가정으로 인정) |
| B | 쓰이는 중인 source에 hit이 나면 dest의 program을 source가 끝난 뒤로 미룬다 | ftl-009 (사용자가 가정으로 인정) |
| C | L2P는 program이 끝나는 순서대로 갱신된다 | ftl-009 (사용자가 가정으로 인정) |
| D | CMCore가 "아직 안 쓰임"을 확인하고 source를 취소하는 일은 한 단계로 일어난다 | 실제 메커니즘은 조사 중 (archi-cert Q-023) |
| E | program은 4KB 단위이고, entry가 가지지 않은 sector는 program을 시작할 때 NAND의 값으로 채운다 | 모델 작성자의 가정 |
| F | CMCore는 hit 통지를 한 번에 하나씩 끝까지 처리한다. CDMA의 결과를 기다리는 동안 다른 통지를 처리하지 않는다 | 모델 작성자의 가정. 실제 CMCore는 big loop로 다른 queue도 확인한다 (ftl-007) |
| G | 선행 조건을 물려받는 규칙(`InheritDep`) | 모델 작성자의 가정. 실제 FW의 방식은 확인되지 않았다 |
| H | partial RAW는 source의 buffer와 NAND를 합쳐서 돌려주며, source의 선행 write가 끝난 뒤에 NAND를 읽는다 | 모델 작성자의 가정. 실제 flow는 조사 중 (archi-cert Q-012) |
| I | cache entry는 끝난 상태이고 그 entry를 가리키는 hit 통지가 남아 있지 않을 때 지운다 | 모델 작성자의 가정. 실제 조건은 archi-cert Q-012 |

## 모델에서 뺀 것

- PartialWriteQueue의 merge 최적화: NAND write 횟수에 영향을 주지만 데이터의 정확성과는 별개다.
- 시간과 성능, buffer 부족, 오류 처리, GC, FCore와 QCore
- hazard 처리의 설계안 비교(archi-cert D-002): 이 모델의 다음 단계다.

## 실행 방법

Java가 필요하다. 처음 실행하면 TLC(`tla2tools.jar` 1.7.4)를 `formal/.tools/`에 내려받는다.

```bash
formal/run.sh cm-hazard CmHazard C1
```

마지막 인자를 `C2`, `C3`, `C1-nodep` 등으로 바꾸면 다른 구성을 검사한다.
