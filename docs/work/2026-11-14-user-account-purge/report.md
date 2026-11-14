# Report: 계정을 지우면 7일 안에 그 계정의 데이터를 모두 지우기

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 위험 라운드를 사람에게 묻지 않았다. 코디네이터 세션이 맡긴 범위로 부분실패·외부호출·시간 결정을 추천대로 정했다 (spec Decisions)
- design: 지운 뒤 바로가 아니라 `account-purge-after`(1d) 뒤에 지운다. 7일은 지우는 시각이 아니라 기한이고, 넘기면 ERROR 로그만 남긴다 (spec Decisions)
- design: 외 3개는 spec Decisions
- account-purge: Hibernate SQL 오류 로그(`org.hibernate.orm.jdbc.error`)를 앱 전체에서 껐다. PostgreSQL 오류 본문에 책 제목 같은 값이 남기 때문이다. 대신 잡아서 처리한 SQL 오류(예: `BOOK_DUPLICATE`)는 로그에 안 남는다. 뒤집으려면 V8을 다른 방법으로 맞춰야 한다

## Assumptions
- account-purge: 실패 로그는 예외 종류와 가장 안쪽 원인의 종류 이름, 내부 사용자 ID(bigint)만 남긴다. 메시지는 남기지 않는다 (위험: 데이터노출)
- account-purge: 한 번 실행에서 `batch-size`개를 지울 때까지 계속 고른다. 실패했거나 잠겨 건너뛴 계정은 세지 않고 그 뒤에서 더 고른다(`OFFSET`). 지운 계정은 표에서 빠지기 때문이다 (위험: 부분실패)
- account-purge: 예약 작업 바깥의 쿼리 실패(고르기, 세기)는 `AccountPurgeSchedule`이 잡아 종류 이름만 ERROR로 남긴다. `@Scheduled` 기본 처리기에 메시지가 가지 않게 한다 (위험: 데이터노출)

## Changes
- account-purge: `application.yml`에 `logging.level` 한 줄을 더했다. plan Touches의 설정 파일 안이지만 spec에 없던 전역 설정이다(Read first)
- account-purge: 저장소 파일 확인(V2)은 짧은 주기 컨텍스트 대신 `StorageDeletionJob.run()`을 이름으로 직접 부른다(test-writer). 1초 주기는 다른 테스트의 `storage_deletions` 줄을 먼저 지운다
- account-purge: V9 서버 기동 시험은 `AcceptanceTest`가 아니라 `com.chaekmeokja.AccountPurgeSettingsStartupTest`(앱 전체를 `SpringApplicationBuilder`로 띄움). 뜨지 않는 컨텍스트는 `AcceptanceTest`가 될 수 없다

- account-purge: 준비 고침 한 번. 전체 실행에서 테스트 DB 연결 상한(100)을 넘어 뒤 테스트(`AgreementVersionChangeTest`, `DeviceStorageTest`)가 실패했다. V11 컨텍스트 풀을 1·쉬는 연결 0으로, V9가 띄우는 앱의 쉬는 연결을 0으로 줄였다. 판정 줄은 그대로

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 부분실패: 늘 실패하는 계정이 `batch-size`개 넘게 쌓이면 뒤 계정을 영영 못 지움 | Medium | fixed | 기한(P-DATA-01)을 넘기게 된다. 지운 수를 세어 그 뒤에서 더 고른다 | 이 층 |
| 데이터노출: 고르기·세기 쿼리 실패가 `@Scheduled` 기본 로그로 메시지째 남음 | Medium | fixed | 종류 이름만 남긴다 | 이 층 |
| 리뷰 ①: `AcceptanceTest`에 `enabled=false`가 없다는 지적 | Medium | kept | 고칠 것이 없다. 테스트 커밋에 `accountPurgeOff`(`@DynamicPropertySource`)가 있다. 리뷰가 잘못 읽음 | 이 층 |
| 데이터노출: Hibernate SQL 오류 로그를 전역으로 끔 | Low | kept | 값이 새는 것을 막는 쪽이 진단보다 중하다. 잡지 않은 예외는 전역 처리기가 스택째 남긴다(Read first) | 이 층 |
| 동시성: reminder 틱의 `reviews` insert와 지우기가 겹칠 때 | Low | kept | 지운 계정은 `reminderProfiles`에서 빠지고, 남은 insert는 외래 키로 실패한다 | 이 층 |
| 새 표를 만드는 모듈이 `AccountPurging`을 잊음 | Low | kept | `users` 삭제가 외래 키로 실패해 WARN·overdue ERROR로 드러난다. 이벤트 Javadoc에 적었다 | 이 층 |
| 시험: V9 실패 쪽이 `Exception`만 봄, V7이 `within` 경계를 안 봄 | Low | kept | 대조군(기본, `after=6h`)이 있어 엉뚱한 이유로는 대개 걸린다 | 이 층 |

## Not tested
- account-purge: `AccountPurgeSchedule`의 `@Scheduled` 연결과 `enabled=false`일 때 빈이 빠지는지
- account-purge: 서버 두 대에서의 동시 실행(V6은 같은 JVM의 두 스레드와 다른 연결의 잠금으로 본다)
- account-purge: 늘 실패하는 계정이 `batch-size`개 넘게 쌓였을 때 뒤 계정이 지워지는지(리뷰 뒤 고친 것, Verify 밖)
- account-purge: 고르기·세기 쿼리가 실패했을 때의 로그
- account-purge: V10의 "user는 다른 기능 모듈을 모른다" 쪽은 구현 전에도 맞다. 구현 전 실패는 event → user 쪽이 냈다
