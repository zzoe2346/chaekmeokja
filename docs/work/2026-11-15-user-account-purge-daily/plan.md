# Plan: 지운 계정 완전 삭제를 하루 한 번(03:00 KST) 끝까지 돌리기

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- `AccountPurgeSchedule`(`fixedDelay` 1h)이 `AccountPurger.purge()`를 부른다. `purge()`는 `batch-size`개를 지우면 멈춘다. `users.deleted_at`에 인덱스가 없다(마이그레이션 최신 V13).
- 먼저 머지: 고칠 머지된 테스트 `server/src/test/java/com/chaekmeokja/acceptance/accountpurge/PData01PurgeBatchSizeTest.java` (폴더 없는 PR, /build가 연다)
- 열린 PR #346·#347(worker)은 이 일과 겹치지 않는다.

## Shape
- `AccountPurgeProperties(String cron, String zone, boolean enabled, int batchSize)`. `interval` 없앰
- `AccountPurgeSchedule.run()`: `@Scheduled(cron = "${chaekmeokja.account-purge.cron}", zone = "${chaekmeokja.account-purge.zone}")`
- `AccountPurger.purge()`: `findPurgeableIds(cutoff, batchSize, leftBehind)`가 빌 때까지
- 마이그레이션 `V14__users_deleted_index.sql`: `ix_users_deleted (deleted_at, id) WHERE deleted_at IS NOT NULL`

## Verify
- 단위: `cd server && ./gradlew test --tests 'com.chaekmeokja.acceptance.accountpurge.*' --tests 'com.chaekmeokja.AccountPurge*'`
- 전체: `cd server && ./gradlew test`

## Units

### 1. 하루 한 번 03:00 KST에 지울 계정을 끝까지 지운다
- Branch: daily-purge
- Depends on: none
- Done when: P-DATA-01
- Tests: V1, V2, V3, V4, V5, V6, V7
- Touches: user application(예약·지우기·설정), user domain(저장소 쿼리 그대로), Flyway 마이그레이션, application.yml, docs/common/data-model.md
- Risk: 시간, 자원소모, 동시성
- Size: S

## App-only
none

## Rejected
- 인덱스를 따로 앞 단위로: 혼자서는 사용자 관점의 동작이 없고 V4 하나뿐이다

## Deferred
none
