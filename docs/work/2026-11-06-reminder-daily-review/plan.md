# Plan: 오늘의 복습 문장과 복습 푸시

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- user에 `users.review_enabled`·`review_notify_at`·`time_zone`·`hide_preview`(V1)와 `devices`(V3)·기기 등록 API가 있다. 기기를 읽는 공개 인터페이스는 없다.
- highlight-my-sentences(32419bd)가 `Highlights`·`deleted_at`·`book_id`·`GET /highlights/{id}`·`/similar`를 만들었다. 마지막 마이그레이션은 `V11`. library의 `todayReview`는 빈 칸이다.
- 열린 PR 없음. 먼저 머지돼야 하는 PR 없음.

## Shape

- `V12__reminder.sql`: `reviews`(spec "데이터") 표와 인덱스 둘. 단위 1에서 만든다.
- reminder(새 모듈): `ReminderTicker.tick()`, 고르기·만들기 서비스, 공개 `TodayReviews.today(userId)` → `Optional<TodayReview(reviewPublicId, highlightId)>`, `PushSender`(application)와 `ApnsPushSender`·`LoggingPushSender`(infra/apns).
- user 공개 더함: `UserAccounts.reminderProfiles(afterUserId, limit)` → `ReminderProfile`, `Devices.pushTargets(userId)`·`remove(deviceId)`.
- highlight 공개 더함: `Highlights.reviewCandidates(userId, createdBefore)`, `forReview(userId, ids)` → `ReviewHighlight`.
- library: `Library`에 `todayReview`, `bookTitle`은 book에서.
- 설정: spec "설정" 표(정책 셋, `chaekmeokja.reminder.*`, `chaekmeokja.push.apns.*`).
- 테스트 도우미(더하기만): 가짜 APNs HTTP 서버(`FakeProviders` 방식, 요청 기록·토큰별 응답·늦게 답하기, 테스트 EC 키로 서명 확인). 서버 클래스를 import하지 않는다(테스트 커밋이 구현 없이 컴파일).

## Verify

- 전체: `cd server && ./gradlew test`
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.reminder.*'`, 단위 2는 `--tests 'com.chaekmeokja.acceptance.library.*'`도, 단위 1은 `--tests 'com.chaekmeokja.ModularityTest' --tests 'com.chaekmeokja.ArchitectureRulesTest' --tests 'com.chaekmeokja.*DirectionTest'`도

## Units

### 1. 사용자마다 날마다 오늘의 문장이 정해진다
- Branch: reminder-today-pick
- Depends on: none
- Done when: RVW-04(고르기), P-RVW-03
- Tests: V1, V2, V3, V4, V5, V6, V8, V9, V37, V42, V43, V54
- Touches: reminder application·domain(새 모듈), 마이그레이션 V12, user 공개(`reminderProfiles`), highlight 공개(`reviewCandidates`), common 설정
- Risk: 시간, 동시성, 권한, 스키마변경, 자원소모
- Size: M

### 2. 서재에서 오늘의 복습 문장을 본다
- Branch: reminder-library
- Depends on: 1
- Done when: RVW-04
- Tests: V7, V10, V11, V12, V13, V14, V15, V16, V44, V45
- Touches: reminder 공개(`TodayReviews`), highlight 공개(`forReview`), library application·api
- Risk: 동시성, 시간, 권한
- Size: M

### 3. 알림을 켠 사용자는 정한 현지 시각에 푸시를 받는다
- Branch: reminder-push-send
- Depends on: 2
- Done when: RVW-01, P-RVW-02, P-RVW-04
- Tests: V17, V18, V19, V20, V21, V22, V23, V24, V40, V41, V46, V47, V48, V53
- Touches: reminder application(`PushSender`)·infra(`ApnsPushSender`), user 공개(`Devices.pushTargets`), common 설정
- Risk: 외부호출, 시간, 권한
- Size: M

### 4. 실패한 푸시는 한 번만, 안 간 것만 다시 보낸다
- Branch: reminder-push-retry
- Depends on: 3
- Done when: RVW-01(중복·실패), P-RVW-05
- Tests: V25, V26, V27, V28, V29, V30, V31, V49, V50, V51, V52
- Touches: reminder application·infra, user 공개(`Devices.remove`)
- Risk: 중복, 외부호출, 동시성
- Size: M

### 5. 푸시 본문과 미리보기 숨김, 키 없는 흉내
- Branch: reminder-push-body
- Depends on: 4
- Done when: RVW-02, RVW-03, P-RVW-06
- Tests: V32, V33, V34, V35, V36, V38, V39
- Touches: reminder application·infra(`LoggingPushSender`, base-url), docs(spec "같이 고칠 문서" 중 고칠 수 있는 것)
- Risk: 데이터노출, 외부호출
- Size: S

## App-only

- 알림을 눌러 S16 카드 열기, 알림 권한 묻기(intent Out of scope의 iOS 화면)

## Rejected

- 표만, API만 하는 단위: 혼자 테스트되지 않는다
- APNs 흉내를 서버 `PushSender`를 구현한 빈으로: 테스트 커밋이 구현 형 없이 컴파일되지 않고, 서명·헤더를 확인하지 못한다(spec Decisions)
- 보내기와 다시 보내기를 한 단위로: 테스트가 25개를 넘어 리뷰가 한 층에서 다 보지 못한다

## Deferred

- spec Deferred 그대로(`review_opened`, 다음 할 일 시각으로 좁히기, 행 정리·완전 삭제, 시간대 바꾼 날 두 번 가는 것, 알림 문구 옮기기)
- `.env.example`의 `APNS_*` 줄과 옛 폴더 `docs/work/2026-10-30-reminder` 지우기: 작업 폴더 흐름이 고칠 수 없는 곳(report Assumptions)
