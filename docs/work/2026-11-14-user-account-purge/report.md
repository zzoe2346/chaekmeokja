# Report: 계정을 지우면 7일 안에 그 계정의 데이터를 모두 지우기

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 위험 라운드를 사람에게 묻지 않았다. 코디네이터 세션이 맡긴 범위로 부분실패·외부호출·시간 결정을 추천대로 정했다 (spec Decisions)
- design: 지운 뒤 바로가 아니라 `account-purge-after`(1d) 뒤에 지운다. 7일은 지우는 시각이 아니라 기한이고, 넘기면 ERROR 로그만 남긴다 (spec Decisions)
- design: 외 3개는 spec Decisions

## Assumptions

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
