# Plan: 계정을 지우면 7일 안에 그 계정의 데이터를 모두 지우기

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `DELETE /me`(`user.application.AccountDeletionService`)는 `deleted_at`을 찍고 이메일·기기·공급자 연결을 지우고 토큰을 폐기한다. 사용자 행과 기능 데이터를 지우는 코드는 없고, `account-purge-within` 설정도 없다.
- 책 삭제 경로가 있다: `BookService.delete` → `BookDeleted`(session) → `SessionsDeleting`(photo, action). 사진 파일은 `storage_deletions` → `StorageDeletionJob`.
- 먼저 머지할 PR 없음.

## Shape

- user 최상위: `AccountPurging(long userId)` 동기 이벤트.
- user application: `AccountPurger.purge()`(계정마다 `TransactionTemplate`), `AccountPurgeSchedule`(`@ConditionalOnBooleanProperty("chaekmeokja.account-purge.enabled")`, `@Scheduled`).
- user domain: `UserRepository`에 지울 계정 고르기, `FOR UPDATE SKIP LOCKED` 잠금, 기한을 넘긴 수 세기. `UserAgreementRepository`·`DeviceRepository`에 `user_id`로 지우기.
- 받는 쪽(`*AccountPurgingListener`, `@EventListener`): book(책마다 `BookDeleted` 뒤 지우기, `BookService.delete`와 같은 몸통), highlight(`ai_correction_usage`, 남은 `highlights`), reminder(`reviews`), event(`idempotency_keys`), auth(`refresh_tokens`, `auth_providers`).
- 설정: `PolicyProperties`에 `accountPurgeWithin`, `accountPurgeAfter`. `chaekmeokja.account-purge.*`는 `AccountPurgeProperties`(user). 시작 때 검사(spec "설정").
- 마이그레이션 없음.

## Verify

- 단위: `./gradlew test --tests 'com.chaekmeokja.acceptance.accountpurge.*' --tests '*UserModuleDirectionTest' --tests '*ModularityTest'`
- 전체: `./gradlew test`

## Units

### 1. 지운 계정의 데이터를 예약 작업이 모두 지운다
- Branch: account-purge
- Depends on: none
- Done when: SET-05, P-DATA-01
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12
- Touches: user(application·domain·최상위 이벤트), book·highlight·reminder·event·auth(application 리스너, domain 리포지토리), common(config 설정), 설정 `application.yml`, 문서 `common/data-model.md`. 모듈 경계를 넘는다(다섯 모듈이 user 이벤트를 받는다)
- Risk: 부분실패, 외부호출, 시간, 동시성, 데이터노출
- Size: M

## App-only

none

## Rejected

- 모듈마다 따로 예약 작업: spec Decisions
- 단위 둘로 나누기(user 작업 + 모듈 리스너): 리스너 없이는 사용자 행이 외래 키에 걸려 지워지지 않아 첫 단위 혼자 테스트할 수 없다

## Deferred

- spec Deferred와 같다
