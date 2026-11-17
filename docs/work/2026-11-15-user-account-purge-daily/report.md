# Report: 지운 계정 완전 삭제를 하루 한 번(03:00 KST) 끝까지 돌리기

plan: [plan.md](plan.md) · Stack: #373~#374

Stopped: none
Reviewed: 2026-11-17

## Read first
- ship: 검사 V에서 한 번 멈췄다. V6("앞 폴더 테스트가 그대로 통과")에 `P-DATA-01 V6` 이름의 테스트가 없었다. 사람이 정해(2026-11-15) 뒤 `test(` 커밋으로 V6 테스트를 더했다. 구현 전에도 통과하는 줄이라 구현 전 실패는 보지 않는다
- design: 서버 여러 대가 03:00에 같이 돌고 `SKIP LOCKED`로 나눈다. ShedLock을 두지 않는다 (spec Decisions)

## Assumptions
- slice: `cron` 형식은 `AccountPurgeProperties`가 `CronExpression.isValidExpression`으로 검사한다. `@Scheduled`의 검사는 `enabled=true`일 때만 돌아서, 끈 채 뜨는 테스트·서버에서도 잘못된 값을 막기 위해서다(V5)
- slice: `zone`은 `ZoneId.of`로 검사한다. 빈 값과 없는 시간대 이름을 같이 막는다(V5)

## Changes
- daily-purge: 테스트 6개를 새 파일 4개에 썼다. V3·V5는 앱 전체를 `SpringApplicationBuilder`로 띄우는 `com.chaekmeokja.AccountPurgeDailyScheduleTest`(뜨지 않는 컨텍스트와 `enabled=true` 컨텍스트는 `AcceptanceTest`가 될 수 없다). V7만 컨텍스트가 하나 더 뜨고 풀은 2다(잡은 연결 하나와 `purge()`의 연결)
- ship: 검사 0 main 뒤처짐을 `gh stack rebase`로 고침
- ship: 검사 V V6 테스트 `PData01PurgeDailyRegressionTest` 더함(사람이 정함)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 동시성: 다른 서버가 그사이 지운 계정도 `leftBehind`로 세어 `OFFSET`이 밀리고 뒤 계정을 이번 실행에서 놓침 (리뷰 ①·② 둘 다) | Medium | fixed | 잠금이 비면 행이 있는지 보고, 없으면 건너뛸 수에 넣지 않는다. 고치는 값이 작다 | 이 층 |
| 시험: V4가 저장소 쿼리가 아니라 테스트가 적은 같은 모양의 SQL로 `EXPLAIN`을 봄 | Medium | kept | spec이 쿼리 문장을 고정했고 이 층은 쿼리를 바꾸지 않는다. 쿼리를 바꾸면 리뷰가 볼 일이다 | 이 층 |
| 자원소모: 한 실행의 길이에 상한이 없음 | Low | kept | spec Decisions대로(위험 라운드). 계정마다 트랜잭션이 따로고 반복은 끝난다 | 이 층 |
| 스키마변경: `users`에 일반 `CREATE INDEX`(쓰기 잠금) | Low | kept | 지운 계정만 담아 작고 금방 끝난다 | 이 층 |
| 시간: 서버마다 03:00에 돎, 놓친 실행은 건너뜀 | Low | kept | spec Decisions대로. `SKIP LOCKED`가 나누고 7일 기한에 여유가 있다 | 이 층 |

## Not tested
- daily-purge: 시각이 되면 `run()`이 실제로 `purge()`를 부르는지(V3은 등록과 다음 실행 시각만 본다)
- daily-purge: `enabled=false`로 뜨면서 cron이 틀린 경우(설정 레코드 검사의 이유. V5는 `enabled=true`로 본다)
- daily-purge: 서버 두 대의 동시 실행과, 그사이 다른 서버가 지운 계정을 `OFFSET`에 넣지 않는 것(리뷰 뒤 고친 것, Verify 밖)
- daily-purge: 실패 계정이 묶음 경계에 걸칠 때(V2는 앞 셋이 실패)
- daily-purge: V6은 앞 폴더 테스트를 다시 돌리는 것이라 구현 전에도 통과한다(지금도 맞음)
