# Report: 해보기 제안의 LLM 비용 줄이기와 끄는 스위치 (ACT-08)

plan: [plan.md](plan.md) · Stack: #349~#351

Stopped: none
Reviewed: 2026-11-17

## Read first
- design: 끈 동안 쌓이는 요청이 상한을 쓰지 않는지와 새 상한을 짝으로 봄 (위험: 자원소모, 묻지 않음, spec Decisions)
- design: 머지된 action 인수 테스트 4개는 판정 대신 테스트 설정을 3·6으로 고정 (spec Decisions)

## Assumptions
- slice: 스위치 테스트는 `@TestPropertySource`로 끔(환경변수 대신 설정 키) (테스트에서 환경변수를 바꾸기 어렵고, 같은 설정 키로 읽힘)

## Changes
- ship: 검사 red가 V5 대조의 구현 전 통과를 잡음. Not tested에 이유를 적음
- 2: `.env.example`의 스위치 줄은 워커 PR과 겹치지 않게 Anthropic 줄 앞에 둠

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 자원소모: 상한 값만 3·6에서 1·3으로 낮춤 | Low | kept | 새 상한에 닿으면 LLM을 부르지 않음, V3·V4·V11이 확인 | action-limits |
| 계약: `maxRegenerations` 값만 바뀜 | Low | kept | 필드·타입 그대로, 앱은 값을 따름(V2) | action-limits |
| 자원소모: 꺼짐에서도 `insertIfAbsent`·`releaseStaleRegenerate`가 스위치보다 먼저 돎 | Medium | kept | `none` 행만 생기거나 롤백됨, LLM·`llm_calls_used` 그대로(V5) | action-switch |
| 동시성: 꺼짐에서 상태를 읽고 선점하지 않음 | Medium | kept | 읽기만 해서 손상 없음, 경쟁하면 409 `SUGGESTION_IN_PROGRESS` | action-switch |
| 계약: 스위치를 바꾼 뒤 같은 완료를 다시 부르면 `next`가 달라짐 | Medium | kept | 서버를 다시 켜야 바뀌어 드묾, 앱은 받은 `next`대로 감 | action-switch |
| 로그: 꺼진 동안 요청마다 `log.info` 한 줄(세션 id만) | Low | kept | 본문 없음 | action-switch |
| 설정: `ACTION_SUGGEST_ENABLED=`(빈 값)일 때 동작 | Low | kept | 확인 안 함, `.env.example`은 "줄이 없으면 켜짐"으로만 적음 | action-switch |
| 테스트: V11의 "남은 호출 1"을 `llm_calls_used` 2로 확인 | Low | kept | 상한 3에서 같은 뜻 | action-limits |

## Not tested
- 2: V5 대조(스위치 켜짐 → 200)는 켜짐이 원래 동작이라 구현 전에도 통과함. 꺼짐 쪽 V5가 구현을 확인함
- 2: V8, V8b, V9, V10은 구현 전에도 통과함(spec "지금도 맞음", V10은 스위치가 없으면 원래 켜짐과 같은 동작)
- 2: 꺼짐에서 오래 멈춘 `generating`을 만나는 경우, 이미 호출 상한에 닿은 세션(같은 503이라 구분 안 됨)
- 2: V1 "켜짐일 때와 같음"은 켜짐·꺼짐 두 클래스가 같은 값을 따로 단언함
- 2: 환경변수 `ACTION_SUGGEST_ENABLED`가 yml 치환으로 실제 연결되는지(설정 키로만 확인)
- 1: 기본 정책 값이 `PolicyProperties` 검증과 맞는지는 기동으로만 확인
- 1: 다시 제안 쪽에서 `llm_calls_used` 2 상태로 세 번째 호출을 선점하는 경계는 따로 확인하지 않음
