# Report: Voyage 키가 없어도 워커가 사진을 분석한다 (WRK-11)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: build: 먼저 머지할 PR #345
Reviewed: none

## Read first
- design: 키가 없는 동안 queued 임베딩 작업에 상한을 두지 않음 (위험: 자원소모, 묻지 않음, spec Decisions)

## Assumptions
- slice: 시작 경고는 `__main__`에서 한 번만 남김 (`Settings`는 로그를 쓰지 않는 값 객체로 둠)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
