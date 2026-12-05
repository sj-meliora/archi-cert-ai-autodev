# CLAUDE.md

이 파일은 이 repo에서 작업하는 Claude를 위한 안내서다.

## 프로젝트 목적

사내 **아키텍트 인증 개인 과제 재도전**(`sj-meliora/archi-cert`, 주제: SMP 아키텍처 설계)을 달성하는 데 필요한 **제반 기술**을 만드는 repo. 이 repo 자체는 인증 과제의 주제가 아니다.

만드는 것:
1. 설계 단계의 정형 검증: 초기 설계의 잠재 리스크(데드락, hazard 누락 등)를 구현 전에 찾는다.
2. 구현·평가 단계의 모사 시뮬레이터: 실제 FW의 동작을 모사해 설계안별 성능을 수치로 비교한다.
3. 위 둘을 사람의 개입을 줄여 개발하는 방법(AI 기반 개발 자동화).

인증 과제의 산출물, 도메인 지식(`kb/`), 설계 결정(`decisions/`)은 `sj-meliora/archi-cert`에서 관리한다. 이 repo의 결과물은 과제에서 검증의 수단으로만 쓰이며, Design Point로 올리지 않는다(`LESSON-LEARNED.md` 다짐 1, 다짐 4).

## 기준 문서

작업 전에 다음 문서를 확인한다.

- [`PROJECT-REQUIREMENTS.md`](PROJECT-REQUIREMENTS.md): 이 repo가 제공해야 하는 것
- [`LESSON-LEARNED.md`](LESSON-LEARNED.md): 2026년 심사평과 다짐
- `sj-meliora/archi-cert`의 `kb/`와 `decisions/`: 도메인 사실과 과제 차원의 결정. 이 repo에서 도메인 사실을 지어내지 않는다.

## 환경

- 이 repo는 집(개인) 머신의 GitHub private repo다.
- 회사 코드와 사내 민감 자료는 올리지 않는다.

## 작업 방식 (사용자 선호)

- **파일은 사용자가 명시적으로 지시할 때만 생성한다.** 먼저 요구사항·구조를 글로 합의하고, 승인 후 생성.
  - 예외: 구조 확정 게이트(`PROJECT-REQUIREMENTS.md` REQ-5)를 통과한 뒤의 시뮬레이터 영역에서는, 승인된 구조와 로드맵 안에서 Claude가 자율적으로 파일을 만든다.
- 스캐폴딩보다 **요구사항·설계를 먼저 못박는 방식**을 선호한다.
- 설계 결정마다 근거가 요구사항·품질 속성까지 한 줄로 이어져야 한다. 심사에서 "왜 이 결정인가"를 앞뒤가 맞게 답할 수 있어야 한다.

## 커밋 / PR 규칙

- **main에 직접 커밋하지 않는다.** 모든 변경은 브랜치를 만들어 PR로 올린다.
- 브랜치 이름은 `claude/<작업-주제>` 형식으로 쓴다. (예: `claude/lesson-learned`)
- 커밋 메시지와 PR 제목은 `type(scope): 한국어 요약` 형식으로 쓴다.
  - type: `docs`(문서·산출물), `feat`(도구·스킬 추가), `fix`(오류 수정), `chore`(설정·정리)
  - scope는 선택이며, 바뀐 영역을 짧게 적는다. (예: `docs(lesson): ...`, `chore(claude): ...`)
- PR 본문에는 요약과 변경 사항을 적는다. 작업 중에는 Draft로 열고, 완료되면 Ready for review로 바꾼다.
- 병합은 squash merge로 한다. 기본적으로 사용자가 병합하고, Claude는 병합하지 않는다.
  - 예외: 구조 확정 게이트를 통과한 뒤의 시뮬레이터 영역 PR은 정답 판정 수단(`PROJECT-REQUIREMENTS.md` REQ-3)을 통과하면 Claude가 병합한다. 구조, 측정 대상 품질 속성, 설계안 정의를 바꾸는 PR은 이 예외에 해당하지 않는다.
