# Report: 앱 시작 길 고치기 (QA13-03, QA13-16, QA13-05)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 제한 시간에 걸린 요청은 취소해 늦은 답이 상태를 덮지 않게 함 (spec Decisions, 위험: 자원소모, 묻지 않음)
- design: 제한 시간 뒤 기기 값으로 가는 길이 최소 버전·동의 확인을 건너뛰지 않음 (spec Decisions, 위험: 인증, 묻지 않음)
- design: 동의 화면 취소는 `AppModel.logout()`을 그대로 불러 안 올라간 사진을 막음 (spec Decisions, 위험: 작업유실, 묻지 않음)

## Assumptions

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
