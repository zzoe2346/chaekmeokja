# Report: 해보기 제안의 LLM 비용 줄이기와 끄는 스위치 (ACT-08)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: build: 먼저 머지할 PR #344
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

## Not tested
