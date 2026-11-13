# Report: 해보기 제안의 LLM 비용 줄이기와 끄는 스위치 (ACT-08)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 끈 동안 쌓이는 요청이 상한을 쓰지 않는지와 새 상한을 짝으로 봄 (위험: 자원소모, 묻지 않음, spec Decisions)
- design: 머지된 action 인수 테스트 4개는 판정 대신 테스트 설정을 3·6으로 고정 (spec Decisions)

## Assumptions
- slice: 스위치 테스트는 `@TestPropertySource`로 끔(환경변수 대신 설정 키) (테스트에서 환경변수를 바꾸기 어렵고, 같은 설정 키로 읽힘)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 자원소모: 상한 값만 3·6에서 1·3으로 낮춤 | Low | kept | 새 상한에 닿으면 LLM을 부르지 않음, V3·V4·V11이 확인 | action-limits |
| 계약: `maxRegenerations` 값만 바뀜 | Low | kept | 필드·타입 그대로, 앱은 값을 따름(V2) | action-limits |
| 테스트: V11의 "남은 호출 1"을 `llm_calls_used` 2로 확인 | Low | kept | 상한 3에서 같은 뜻 | action-limits |

## Not tested
- 1: 기본 정책 값이 `PolicyProperties` 검증과 맞는지는 기동으로만 확인
- 1: 다시 제안 쪽에서 `llm_calls_used` 2 상태로 세 번째 호출을 선점하는 경계는 따로 확인하지 않음
