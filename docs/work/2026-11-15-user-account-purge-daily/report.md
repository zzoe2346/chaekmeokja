# Report: 지운 계정 완전 삭제를 하루 한 번(03:00 KST) 끝까지 돌리기

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: build: 먼저 머지할 PR #371
Reviewed: none

## Read first
- design: 서버 여러 대가 03:00에 같이 돌고 `SKIP LOCKED`로 나눈다. ShedLock을 두지 않는다 (spec Decisions)

## Assumptions
- slice: `cron` 형식은 `AccountPurgeProperties`가 `CronExpression.isValidExpression`으로 검사한다. `@Scheduled`의 검사는 `enabled=true`일 때만 돌아서, 끈 채 뜨는 테스트·서버에서도 잘못된 값을 막기 위해서다(V5)
- slice: `zone`은 `ZoneId.of`로 검사한다. 빈 값과 없는 시간대 이름을 같이 막는다(V5)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
