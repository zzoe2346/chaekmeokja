# Spec: 지운 계정 완전 삭제를 하루 한 번(03:00 KST) 끝까지 돌리기

intent: [intent.md](intent.md) · previous: [`2026-11-14-user-account-purge`](../2026-11-14-user-account-purge/spec.md)
depends: none
roadmap: 2
linear: SEO-93

## Design

API는 바뀌지 않는다. 지우는 표, 순서, 계정마다 한 트랜잭션, 로그는 앞 폴더 그대로다. 바뀌는 것은 언제 도는지, 한 번에 얼마나 지우는지, 고르는 쿼리의 인덱스다.

### 흐름 (앞 폴더 "흐름"에서 바뀌는 줄만)

1. `AccountPurgeSchedule`이 `@Scheduled(cron = "${chaekmeokja.account-purge.cron}", zone = "${chaekmeokja.account-purge.zone}")`로 `AccountPurger.purge()`를 부른다. `fixedDelay`·`initialDelay`와 `interval` 설정은 없앤다.
2. `purge()`는 지울 차례가 된 계정(`deleted_at <= now - account-purge-after`)을 `deleted_at, id` 순으로 `batch-size`개씩 고르고, 더 고를 것이 없을 때까지 되풀이한다.
   - 지운 계정은 표에서 빠진다. 지우지 못한 계정(실패, 다른 서버가 잠금)은 세어 두고 다음 묶음은 그 뒤에서 고른다(`OFFSET`, 앞 폴더 report Assumptions 그대로).
   - 고른 묶음이 비면 끝난다. 지우지 못한 계정은 다음 날 실행이 다시 고른다.
3. 끝에 기한 넘긴 계정을 세고 ERROR 로그를 남기는 것은 그대로다.

### 설정 (`application.yml`)

| 이름 | 값 | 앱에 | 근거 |
| --- | --- | --- | --- |
| `chaekmeokja.account-purge.cron` | `0 0 3 * * *` | 아니오 | 하루 한 번 03:00. Spring cron(초 분 시 일 월 요일) |
| `chaekmeokja.account-purge.zone` | `Asia/Seoul` | 아니오 | cron을 읽는 시간대. 저장·전달 시각은 그대로 UTC |
| `chaekmeokja.account-purge.batch-size` | `20` | 아니오 | 한 번에 고르는 계정 수(묶음 크기). 한 실행의 상한이 아니다 |
| `chaekmeokja.account-purge.enabled` | `true` | 아니오 | 그대로. 테스트가 `false`로 끄고 직접 부른다 |
| ~~`chaekmeokja.account-purge.interval`~~ | | | 없앤다 |

`AccountPurgeProperties`는 `(String cron, String zone, boolean enabled, int batchSize)`가 된다. `cron`·`zone`은 `@NotBlank`.

### 데이터

새 Flyway 마이그레이션 하나(번호는 `/build` 때 main의 다음 번호, 지금은 V14):

```sql
CREATE INDEX ix_users_deleted ON users (deleted_at, id) WHERE deleted_at IS NOT NULL;
```

- 지운 계정만 담는다. 지운 계정은 1~2일 뒤 행째 사라지므로 인덱스는 늘 작다.
- 고르기(`… WHERE deleted_at IS NOT NULL AND deleted_at <= ? ORDER BY deleted_at, id LIMIT ? OFFSET ?`)와 세기(`count(*) … WHERE deleted_at IS NOT NULL AND deleted_at <= ?`)가 쓴다. 쿼리 문장은 바꾸지 않는다.

### 같이 고칠 문서

- `common/data-model.md` "계정 삭제" 줄: 하루 한 번 03:00 KST, 끝까지 지움, `ix_users_deleted`
- `server/src/main/resources/application.yml` 주석: 설정 표대로

### 이미 나간 앱

- 나간 앱이 없다. API는 그대로다.

## Decisions

<!-- 읽음: docs/work/2026-11-14-user-account-purge/ intent·spec·report (앞 폴더), AccountPurger·AccountPurgeSchedule·AccountPurgeProperties·UserRepository·application.yml (바꿀 코드), V1__init.sql (users 인덱스), docs/dev/risk.md (시간·자원소모·동시성), docs/common/data-model.md "계정 삭제", docs/dev/roadmap.md (순서 2), server/CLAUDE.md (마이그레이션·시간 규칙), acceptance/accountpurge/PData01PurgeBatchSizeTest·PurgeSetup, ReminderTicker (끝까지 도는 묶음 방식) -->

- 03:00 KST 하루 한 번(사람이 정함, 2026-11-15). 가장 늦게 지우는 경우는 지운 뒤 약 2일이다(03:01에 지우면 다음 날 03:00은 1일이 안 됨). 7일 기한에 실패를 다시 시도할 여유가 약 5번 남는다.
- 놓친 실행은 다시 하지 않는다. 03:00에 서버가 꺼져 있거나 배포 중이면 그날은 건너뛴다. 버린 것: 서버가 뜰 때 한 번 더 돌기(배포마다 돌고 여러 서버가 같이 돈다). 가장 늦어도 약 3일이고, 넘기면 기한 초과 ERROR 로그가 알린다 (위험: 시간)
- 한 번 실행은 고를 것이 없을 때까지 돈다. 상한(최대 시간)을 두지 않는다. 버린 것: 실행마다 최대 30분. 계정마다 트랜잭션이 따로라 연결은 계정 하나 동안만 잡히고, 지우지 못한 계정은 `OFFSET`으로 건너뛰어 반복은 반드시 끝난다 (위험: 자원소모)
- `batch-size`는 남기고 뜻을 "한 번에 고르는 묶음 크기"로 바꾼다. `ReminderTicker`(`batch-size`명씩 끝까지)와 같은 방식이다. 고르기 쿼리 하나가 가져오는 행 수를 묶어 둔다.
- 서버 여러 대는 모두 03:00에 같이 돈다. 사용자 행 `FOR UPDATE SKIP LOCKED`로 한 계정은 한 서버만 지운다(앞 폴더 그대로). 다른 서버가 잡은 계정 때문에 `OFFSET`이 밀려 어느 서버도 고르지 못한 계정이 생길 수 있으나, 잡은 서버가 끝까지 돌며 지우거나 다음 날 실행이 고른다. ShedLock을 두지 않는다 (위험: 동시성, 묻지 않음)
- cron과 시간대는 설정 값이다. 코드에 박지 않는다(루트 규칙). 한국에는 서머타임이 없어 03:00이 없거나 두 번인 날이 없다.
- 부분 인덱스 `(deleted_at, id) WHERE deleted_at IS NOT NULL`. 버린 것: 전체 인덱스 `(deleted_at)`. 지우지 않은 계정의 null까지 담아 사용자 수만큼 커지고, 정렬 `deleted_at, id`를 다 덮지 못한다.
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/accountpurge/PData01PurgeBatchSizeTest.java` "P-DATA-01 V11 batch-size=2로 지운 계정 셋(지운 순 A·B·C)에서 purge() 한 번 → A·B만 지워지고 C의 users 행 남음 / 다시 purge() → C도 없음" (새 동작: V1)
- 앞 폴더 report "Not tested"의 `@Scheduled` 연결·`enabled=false`일 때 빈이 빠지는지를 이번에 Verify로 넣는다(V3). 주기를 바꾸는 일이라 연결을 확인하지 않으면 아무 테스트도 이 변경을 보지 않는다.
- Dependencies: none

## Verify

인수 테스트는 `acceptance/accountpurge/`. 예약은 `AcceptanceTest`가 끈 그대로이고 테스트가 `AccountPurger.purge()`를 직접 부른다(앞 폴더와 같다). 시계는 `TestClock`.

- V1 (P-DATA-01) `batch-size=2`로 지울 차례가 된 계정 셋(A·B·C)과 지운 지 1일이 안 된 계정 D에서 `purge()` 한 번 → A·B·C의 `users` 행 0 / D의 `users` 행과 책은 남음. 그리고 `batch-size=2`로 지울 차례가 된 계정 넷(두 번째 묶음이 꼭 차고 세 번째가 빔)에서 `purge()` 한 번 → 넷 모두 `users` 행 0
- V2 (P-DATA-01) `batch-size=2`로 지울 차례가 된 계정 다섯 중 앞 셋(A·B·C, 지운 순)의 `reading_sessions` 삭제가 실패하게 하고(테스트 DB 트리거) `purge()` 한 번 → 10초 안에 끝남, 뒤 둘(D·E)의 `users` 행 0, A·B·C의 `users` 행은 남음 / 트리거를 지우고 `purge()` → A·B·C도 0
- V3 (P-DATA-01) `enabled=true`로 뜬 앱의 예약 작업 목록(`ScheduledTaskHolder`)에 `AccountPurgeSchedule.run`이 cron 작업으로 하나 있고, 그 trigger의 다음 실행 시각이 `2026-11-15T00:00:00Z` 기준 `2026-11-15T18:00:00Z`(03:00 KST) / `cron=0 30 4 * * *`, `zone=UTC`로 뜨면 같은 기준에서 `2026-11-15T04:30:00Z` / `enabled=false`로 뜨면 목록에 `AccountPurgeSchedule.run`이 없음
- V4 (P-DATA-01) 마이그레이션 뒤 `pg_indexes`에 `ix_users_deleted`가 있고 정의에 `(deleted_at, id)`와 `WHERE (deleted_at IS NOT NULL)`가 있음 / `SET enable_seqscan = off`인 연결에서 고르기 쿼리와 세기 쿼리의 `EXPLAIN`이 `ix_users_deleted`를 씀(인덱스가 없으면 `Seq Scan`)
- V5 (P-DATA-01) `chaekmeokja.account-purge.cron`이 빈 값이거나 `abc`이면 → 서버가 뜨지 않음 / `zone`이 빈 값이면 → 뜨지 않음 / 기본 설정은 뜸
- V6 (SET-05, P-DATA-01) 앞 폴더의 V1~V10, V12 테스트(모든 표 삭제, 파일, 1일 경계, 열린 세션, 부분 실패, 잠금, 기한 로그, 로그 내용, 설정, 모듈 방향, 워커 작업)가 그대로 통과 (지금도 맞음: 이번 변경은 지우는 내용과 계정 하나의 트랜잭션을 바꾸지 않는다)
- V7 (P-DATA-01) `batch-size=2`로 지울 차례가 된 계정 A·B·C·D(지운 순)에서 테스트가 다른 연결로 A의 `users` 행을 `FOR UPDATE`로 잡은 채 `purge()` → 5초 안에 끝남, B·C·D의 `users` 행 0, A는 남음 / 잡은 것을 놓고 `purge()` → A도 0

## Deferred

- 7일을 넘긴 계정의 알림을 로그보다 강하게(알림 채널): 앞 폴더 Deferred 그대로
- 서버가 03:00에 꺼져 놓친 실행을 기동 때 메우기: 놓침이 잦아지면(배포 시각이 03:00과 겹치는 등) 다시 본다
- 다른 예약 작업(복습 1분, 저장소 파일 지우기 5분)의 주기: 이 일 밖
