# Spec: 오늘의 복습 문장과 복습 푸시

intent: [intent.md](intent.md) · previous: 옛 기획 [`2026-10-30-reminder`](../2026-10-30-reminder/spec.md)의 RVW-01~04·P-RVW-01~03
depends: 2026-11-05-highlight-my-sentences (`highlights.book_id`·`deleted_at` 쓰임, `Highlights` 공개 API, `GET /highlights/{id}`·`/similar`가 카드 계약이다. `highlights` 표 자체는 그 폴더가 기대는 2026-11-05-review-look-back이 만든다)
roadmap: 8

이 폴더가 RVW-01~04와 P-RVW-01~06의 기준 문서다. 푸시 보내기와 중복 막기는 [ADR 0026](../../dev/decisions/0026-review-push-apns.md)을 따른다. 되짚어 보기(`review` 모듈)와 다른 기능이다. 이 폴더의 표는 `reviews`, 모듈은 `reminder`다.

## Design

### 흐름

```
reminder 예약 작업(1분마다)
  └─ 살아 있는 사용자를 차례로(user의 UserAccounts.reminderProfiles)
       ├─ ① 현지 오늘 행이 없으면 고르고 만든다 (ON CONFLICT DO NOTHING)
       └─ ② 알림을 켰고 지금이 [정한 시각, 정한 시각 + 늦은 한도) 안이면
             pending → sending 선점(커밋) → APNs(트랜잭션 밖) → sent / pending(다시) / failed
GET /library ── 오늘 행이 없으면 ①을 그 자리에서 ── todayReview
앱: 푸시의 highlightId로 GET /highlights/{id}, /similar (highlight 폴더)
```

### 오늘의 문장 고르기 (P-RVW-03)

- 오늘 = 그 사용자의 `users.time_zone`으로 본 지금의 날짜. `review_date`는 행을 만들 때의 이 날짜다.
- 후보: 그 사용자의 문장 중 `review_status = 'confirmed'`, `deleted_at IS NULL`, `created_at < 오늘 현지 0시(UTC로 바꾼 값)`. highlight의 `Highlights.reviewCandidates(userId, createdBefore)`가 `(id, createdAt)` 목록을 준다.
- 순서:
  1. `reviews`에 한 번도 없는 문장. 그중 `created_at` 오름차순, 같으면 `id` 오름차순.
  2. 없으면 마지막 `review_date`가 가장 오래된 문장. 같으면 `created_at` 오름차순, `id` 오름차순.
- 후보가 없으면 `highlight_id = null`인 행을 만든다("오늘은 복습 없음"). 그날 안에는 다시 고르지 않는다. 오늘 남긴 문장은 어차피 내일부터 후보다.
- 알림을 껐는지와 상관없이 만든다(RVW-04, intent Q3).
- 만들기: `INSERT … ON CONFLICT (user_id, review_date) DO NOTHING` 뒤 다시 읽는다. 동시에 만들어도 행은 하나다.
- 시간대를 바꾸는 경우:
  - 날짜가 앞으로 가면 그 날짜의 새 행이 생긴다(실제 24시간 안에 두 번 뽑힐 수 있음).
  - 날짜가 뒤로 가면 이미 있는 그 날짜 행을 쓴다.

### 오늘의 문장이 "없는" 경우

- 아래면 `todayReview: null`이고 푸시를 보내지 않는다. 다른 문장으로 바꾸지 않는다(P-RVW-03 ③).
  - 행의 `highlight_id`가 null이다. 후보가 없었거나, 책을 지워 문장이 실제로 지워졌다(`ON DELETE SET NULL`).
  - 문장이 지금 `deleted_at`이 찍혔거나 `confirmed`가 아니다. `Highlights.forReview`의 `active = false`다.
- 행은 남겨 둔다. 그래서 그날 다시 고르지 않는다.

### 푸시 보내기 (RVW-01·02, ADR 0026)

- 대상 행: 오늘 행, `push_status = 'pending'`, 사용자 `review_enabled = true`, 문장 `active`, 현지 `review_date` + `review_notify_at` ≤ 지금 < 그 시각 + `review-push-late-limit`(P-RVW-04).
  - 현지 시각이 서머타임으로 없으면 `ZonedDateTime.of`의 규칙대로 뒤로 민다.
  - 한도가 지나면 그날은 보내지 않는다. 행은 `pending`으로 남는다.
- 선점: `UPDATE reviews SET push_status = 'sending', push_attempts = push_attempts + 1, push_claimed_at = 지금 WHERE id = ? AND push_status = 'pending'`. 1행이면 내 것이고 커밋한 뒤 보낸다. 0행이면 다른 서버가 집었으므로 넘긴다.
- 기기: user의 `Devices.pushTargets(userId)`(`deviceId`, `pushToken`). 없으면 `push_status = 'no_device'`.
- 기기마다 `POST {base-url}/3/device/{pushToken}`를 보낸다.
  - 헤더: `authorization: bearer <ES256 JWT>`, `apns-topic`, `apns-push-type: alert`, `apns-priority: 10`, `apns-expiration`(정한 시각 + 늦은 한도, epoch 초), `apns-collapse-id: <reviewId>`.
  - 본문:
    - 보통: `{ "aps": { "alert": { "title": "예전에 먹은 문장, 다시 꺼내 볼까요?", "body": "<문장>" }, "sound": "default" }, "reviewId": "rv_...", "highlightId": "hl_..." }`
    - 미리보기 숨김(`hide_preview`): `{ "aps": { "alert": { "title": "오늘의 문장이 도착했어요" }, "sound": "default" }, "reviewId", "highlightId" }`. 문장 본문은 어디에도 없다.
  - `<문장>`: 보일 글(`edited_text` 아니면 `text`)을 보낼 때 읽는다. `review-push-body-max-chars`(150)자를 넘으면 그 길이까지 자르고 `…`를 붙인다(P-RVW-06, APNs 본문 4KB 한도). 저장하지 않는다.
- 결과(기기들을 모아서):
  - 하나라도 200 → `sent`, `push_sent_at = 지금`.
  - 410 `Unregistered`, 400 `BadDeviceToken`·`DeviceTokenNotForTopic` → 그 기기 행을 지운다(`Devices.remove(deviceId)`). 그 기기는 실패로 센다.
  - 모두 "확실히 안 감"(연결 실패, 429, 500, 503)이고 `push_attempts < review-push-max-attempts`(3) → `pending`으로 돌려 다음 차례에 다시 한다(P-RVW-05).
  - 시간 초과(`apns-timeout` 5초)는 갔을 수도 있으므로 보낸 것으로 보고 `sent`로 둔다.
  - 그 밖(403 토큰 오류, 다시 하기를 다 씀, 모든 기기 무효) → `failed`.
- 서버가 `sending`에서 죽으면 그 행은 `sending`으로 남고 그날 푸시는 빠진다. 최대 한 번이다(ADR 0026).
- 발송 기록 `review_push_sent`는 `reviews.push_sent_at`으로 DB에서 센다. 이벤트 표에는 쓰지 않는다.

### APNs 연결 (ADR 0026)

- `reminder/infra/apns`의 `ApnsPushSender`가 JDK `HttpClient`(HTTP/2, 하나를 재사용)를 쓴다.
- 인증 토큰: ES256 JWT(`iss` = team-id, `iat`, 헤더 `kid` = key-id). auth의 애플 client_secret처럼 Nimbus로 서명한다. 만든 토큰을 `apns-token-refresh`(50분)마다 새로 만들고 그 사이에는 재사용한다. 애플은 20분보다 자주 바꾸는 것과 1시간 넘은 토큰을 거절한다. 시각은 `Clock`에서 읽는다.
- 키가 비어 있으면(`team-id`·`key-id`·`private-key` 중 하나라도) `LoggingPushSender`가 대신한다.
  - 실제로 보내지 않고 기기마다 200으로 본다.
  - 로그는 `reviewId`와 기기 수만 남긴다.
  - 서버가 뜰 때 "APNs 키 없음, 푸시를 보내지 않음"을 한 번 남긴다.
- `base-url`: `APNS_ENVIRONMENT`가 `production`이면 `https://api.push.apple.com`, 아니면 `https://api.sandbox.push.apple.com`. 테스트는 `chaekmeokja.push.apns.base-url`로 가짜 서버를 가리킨다.

### 로그에 남기지 않는 것 (위험: 데이터노출)

- 남기는 것: `reviewId`, 기기 수, HTTP 상태, APNs `reason`, 예외 종류.
- 남기지 않는 것: 문장 본문, 푸시 토큰, JWT, 요청·응답 본문. 실패 로그에 요청 내용을 붙이지 않는다.
- `reviews`에는 본문을 두지 않는다. 본문은 보낼 때 문장에서 읽는다.

### 예약 작업

- `ReminderTicker.tick()`: `@Scheduled(fixedDelayString = "${chaekmeokja.reminder.tick-interval}")`(1분).
  - 살아 있는 사용자를 `user_id` 순으로 `reminder-batch-size`(500)명씩 끝까지 돈다.
  - 사용자 한 명이 실패해도 다음 사람으로 간다(예외 종류와 사용자 내부 ID만 로그).
- 여러 서버에서 동시에 돌아도 된다. 만들기는 유일 인덱스가, 보내기는 선점 UPDATE가 막는다. 잠금 라이브러리는 쓰지 않는다.
- `chaekmeokja.reminder.tick-enabled=false`면 예약하지 않는다. 테스트는 끄고 `tick()`을 직접 부른다.

### GET /library의 todayReview (RVW-04)

```json
"todayReview": { "reviewId": "rv_...", "highlight": { "id": "hl_...", "text": "…", "bookTitle": "…", "page": 132, "savedAt": "2026-11-01T12:00:00Z" } }
```

- library가 reminder의 `TodayReviews.today(userId)`를 부른다. 오늘 행이 없으면 그 자리에서 고르고 만든다(작업이 늦었을 때).
  - 돌려주는 것: `Optional<TodayReview(reviewPublicId, highlightId)>`. 위 "없는" 경우면 빈 값이다.
- `text`·`page`·`savedAt`은 `Highlights.forReview`에서, `bookTitle`은 book에서 library가 붙인다. `text`는 보일 글이고 자르지 않는다.
- 알림 설정과 상관없이 준다. 같은 날은 몇 번 불러도 같은 `reviewId`다.

### 데이터

새 마이그레이션 `V12__reminder.sql` (highlight의 `V11` 다음).

- `reviews` (reminder)

| 칸 | 뜻 |
| --- | --- |
| `id` | bigint PK |
| `public_id` | `rv_`, 유일 |
| `user_id` | FK `users` `ON DELETE CASCADE` |
| `highlight_id` | FK `highlights` `ON DELETE SET NULL`, null 가능(그날 복습 없음) |
| `review_date` | date, 사용자 현지 날짜 |
| `push_status` | `pending`·`sending`·`sent`·`no_device`·`failed`, 기본 `pending` |
| `push_attempts` | int, 기본 0 |
| `push_claimed_at`, `push_sent_at` | null 가능 |
| `created_at`, `updated_at` | |

- 인덱스:
  - 유일 `(user_id, review_date)`
  - `(highlight_id, review_date desc)`: 고를 때 문장별 마지막 날짜를 찾는다

### 설정

| 키 | 기본 | 앱에 | 뜻 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.review-push-late-limit` | `1h` | 아니오 | P-RVW-04 |
| `chaekmeokja.policies.review-push-max-attempts` | 3 | 아니오 | P-RVW-05 |
| `chaekmeokja.policies.review-push-body-max-chars` | 150 | 아니오 | P-RVW-06 |
| `chaekmeokja.reminder.tick-interval` | `1m` | 아니오 | 예약 작업 주기 |
| `chaekmeokja.reminder.tick-enabled` | `true` | 아니오 | 테스트는 `false` |
| `chaekmeokja.reminder.batch-size` | 500 | 아니오 | 한 번에 읽는 사용자 수 |
| `chaekmeokja.push.apns.team-id`·`key-id`·`private-key`·`topic` | 환경 변수 `APNS_*` | 아니오 | 비면 `LoggingPushSender` |
| `chaekmeokja.push.apns.base-url` | `APNS_ENVIRONMENT`로 정함 | 아니오 | 테스트는 가짜 서버 |
| `chaekmeokja.push.apns.timeout` | `5s` | 아니오 | 요청 하나 |
| `chaekmeokja.push.apns.token-refresh` | `50m` | 아니오 | 인증 토큰 다시 만들기 |

- `.env.example`에 빈 값으로 더한다: `APNS_TEAM_ID=`, `APNS_KEY_ID=`, `APNS_PRIVATE_KEY=`(.p8 내용, 줄바꿈은 `\n`), `APNS_TOPIC=`(앱 번들 ID), `APNS_ENVIRONMENT=sandbox`. `.gitignore`가 이미 `*.p8`·`.env`를 막는다.

### 정책

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-RVW-01 | 알림 기본 시간 | 오후 9시(`default-review-time`, user-settings) | 옛 기획 그대로 |
| P-RVW-02 | 알림 빈도 | 하루 1회(오늘 행 하나, 행마다 한 번) | 옛 기획 그대로 |
| P-RVW-03 | 복습 문장 고르기 | 옛 기획 그대로(위 "고르기"). 알림을 끈 사용자도 매일 뽑힌다 | 뽑힌 날 = 복습한 날 |
| P-RVW-04 | 늦은 발송 한도 | 정한 시각에서 1시간 | 밤 9시 알림이 새벽에 오지 않게(intent Q4) |
| P-RVW-05 | 다시 보내기 | 확실히 안 간 실패만, 한 행에 모두 3번 | 두 번 가는 것보다 빠지는 편이 낫다(ADR 0026) |
| P-RVW-06 | 푸시 본문 길이 | 150자, 넘으면 자르고 `…` | 문장은 2000자까지라 APNs 4KB를 넘을 수 있다. 잠금 화면에 보이는 길이도 짧다 |

### 모듈

- `reminder`(새로): `reviews`, `ReminderTicker`, `PushSender`(application)와 `ApnsPushSender`·`LoggingPushSender`(infra). 공개: `TodayReviews.today(userId)`.
- `user`:
  - `UserAccounts.reminderProfiles(afterUserId, limit)` → `ReminderProfile(userId, zoneId, reviewEnabled, notifyAt, hidePreview)`. 지운 계정은 빠진다.
  - `Devices.pushTargets(userId)`, `Devices.remove(deviceId)`.
- `highlight`:
  - `Highlights.reviewCandidates(userId, createdBefore)`
  - `Highlights.forReview(userId, highlightIds)` → `ReviewHighlight(id, publicId, text, bookId, page, createdAt, active)`
- `library`: `todayReview`를 채운다(reminder·highlight·book).
- 의존: reminder → user·highlight, library → reminder. reminder는 library를 모르고, highlight·user는 reminder를 모른다(ADR 0008 검사).

### 지울 때

- 문장 지우기(highlight, 소프트): 행은 그대로이고 `active = false`라 그날 복습 없음. 다음 날부터 후보에서 빠진다.
- 책 지우기: 사진 → 문장이 실제로 지워지고(`image_id` cascade), `reviews.highlight_id`는 null이 된다. 그날 복습 없음. 리스너는 두지 않는다.
- 계정 지우기: `reminderProfiles`와 `TodayReviews`가 지운 계정을 보지 않는다(인증이 이미 막는다). 행의 완전 삭제는 `users` 행을 지울 때 cascade로 된다(완전 삭제 작업은 미룸).

### 같이 고칠 문서

- `common/data-model.md`: `REVIEWS`에 `public_id`·`push_status`·`push_attempts`·`push_claimed_at`·`created_at`·`updated_at`, `highlight_id` null 가능(SET NULL), `V12` 설명.
- `common/events.md`: `review_push_sent` 출처를 "서버(`REVIEWS.push_sent_at`)"로.
- `common/screens.md`: 시안 지도 S16의 기준을 이 폴더로.
- `work/2026-11-04-book-library`는 머지된 폴더라 고치지 않는다. `todayReview` 뜻은 이 폴더가 기준이다.
- `work/README.md`: 옛 형식 표에서 `2026-10-30-reminder` 줄을 지우고 옛 폴더도 지운다.
- `dev/decisions/README.md` D18의 반영한 곳을 이 폴더로.

### 이미 나간 앱

- 나간 앱이 없다. `todayReview`는 칸이 이미 있고 값만 채운다. 푸시 본문은 처음 생긴다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | RVW-01·02·04, 푸시 본문의 ID(RVW-03), 지울 때 처리 | 사람이 정함(intent Q1). 카드 전용 API는 없다(D18) |
| `review_opened` | 범위 밖 | 사람이 정함(Q2). `POST /events` 수집 전체가 딸려 온다 |
| 알림 끈 사용자 | 매일 행을 만든다 | 사람이 정함(Q3) |
| 늦은 발송 | 1시간 지나면 그날은 안 보냄 | 사람이 정함(Q4). 늦게라도 보내면 새벽에 울린다 |
| [위험: 외부호출] APNs 보내기 | JDK `HttpClient` + Nimbus ES256, ADR 0026대로 | Pushy는 Netty가 딸려 오고, FCM은 외부 서비스와 iOS SDK가 하나 더 생긴다. 기준 5(JDK로 짧게) (위험: 외부호출) |
| [위험: 외부호출] 로컬·테스트 흉내 | 키가 비면 `LoggingPushSender`, 테스트는 가짜 APNs HTTP 서버(`FakeProviders` 방식) | 목 빈은 서명·헤더·본문을 확인하지 못한다 (위험: 외부호출) |
| [위험: 중복] 여러 서버의 발송 | 보내기 전 `pending → sending` 조건부 UPDATE를 커밋, 최대 한 번 | 보낸 뒤 기록하면 죽을 때 두 번 간다. ShedLock은 라이브러리와 표가 늘고 보내기 중복은 따로 막아야 한다 (위험: 중복) |
| [위험: 동시성] 같은 날 두 번 뽑힘 | `(user_id, review_date)` 유일 + `ON CONFLICT DO NOTHING` 뒤 다시 읽기 | `exists` 확인 뒤 insert는 작업과 `GET /library`가 겹치면 둘이 된다 (위험: 동시성) |
| [위험: 시간] 새벽 배치 | 1분 작업이 사용자마다 현지 날짜로 행을 만들고, `GET /library`도 없으면 만든다 | 정해진 시각 한 번의 배치는 시간대마다 자정이 달라 맞지 않는다 (위험: 시간) |
| [위험: 시간] 시간대 바꾸기 | 앞으로 가면 새 행, 뒤로 가면 있는 행. 서머타임 빈 시각은 뒤로 | 드문 일이라 두 번 뽑히는 것을 받아들인다 (위험: 시간) |
| [위험: 데이터노출] 본문 | 보낼 때만 읽고 저장·로그·이벤트에 없음, 숨김이면 본문 없음 | 사람이 정함(R3) (위험: 데이터노출) |
| 시간 초과 | 보낸 것으로 본다 | 시간 초과는 안 갔다는 뜻이 아니다(risk.md [5]). 최대 한 번과 맞춘다 |
| 무효 토큰 | 410·`BadDeviceToken`·`DeviceTokenNotForTopic`이면 기기 행 지우기 | 남겨 두면 매일 실패하고 애플이 반복 요청을 나쁘게 본다 |
| 후보 없는 날 | `highlight_id = null` 행 | 행이 없으면 1분마다 다시 고르고, 그날 남긴 문장이 같은 날 뽑힐 수 있다 |
| 문장 FK | `ON DELETE SET NULL` | cascade면 책을 지운 날 행이 사라져 다른 문장이 다시 뽑힌다(P-RVW-03 ③) |
| 모듈 경계 | 후보와 카드 값은 highlight 공개 메서드, 사용자 설정과 기기는 user 공개 메서드 | 남의 표를 조인하면 경계를 넘는다(ADR 0008, highlight의 `book_id` 결정과 같은 이유) |
| 사용자 훑기 | 1분마다 살아 있는 사용자 전부를 500명씩 | MVP 사용자 수에서는 충분하다. 시간대로 좁히는 최적화는 미룬다 (위험: 자원소모, 묻지 않음) |
| `apns-collapse-id` | `reviewId` | 혹시 두 번 가도 기기에서 하나로 합쳐진다 |
| 기기 여러 대 | 모두에게 보내고 하나라도 200이면 `sent` | 한 사람이 폰을 바꿨을 때도 받게 |

- Dependencies: none (JDK `HttpClient`, Nimbus는 `spring-boot-starter-security-oauth2-resource-server`에 이미 있다)

<!-- 읽음: docs/work/2026-10-30-reminder/{intent,spec}.md (옛 기획), docs/common/{data-model,events,conventions,screens}.md, docs/dev/{roadmap,risk}.md, docs/product/{concept,metrics}.md, docs/open-questions.md, server/CLAUDE.md, docs/work/2026-11-04-{user-settings,book-library}/spec.md, 브랜치 work/2026-11-05-{highlight-my-sentences,review-look-back,photo-capture,action-suggest}/docs의 spec (계약, 마이그레이션 번호), server/src/test/.../FakeProviders.java (가짜 공급자 방식), .env.example·.gitignore (키 자리) -->

## Verify

모두 HTTP 입구, DB, 가짜 APNs 서버로 확인한다.
- 문장은 `highlights` 행을 직접 넣거나 review 도우미로 만든다.
- 시각은 테스트 시계로 움직이고, 예약 작업은 `ReminderTicker.tick()`을 직접 부른다.
- 가짜 APNs는 받은 요청(경로, 헤더, 본문)을 기록하고, 기기 토큰마다 정한 응답(200, 410, 503, 늦게 답하기)을 준다.
- 사용자는 `time_zone = Asia/Seoul`, 알림 `21:00`으로 시작한다(달리 적지 않으면).

- 고르기 (P-RVW-03)
  - V1 (P-RVW-03) 문장 A(11/1), B(11/2), C(11/3)를 남김, 11/4 0시 넘어 `tick` → 오늘 행이 A / 11/5 → B / 11/6 → C / 11/7 → A(마지막 날짜가 가장 오래됨)
  - V2 (P-RVW-03) 11/4 10:00 KST에 D를 남김, 11/4의 행이 이미 있음 → 11/4는 그대로 A / 11/5에 D가 한 번도 안 뽑혀 먼저 나옴
  - V3 (P-RVW-03) 문장 없는 사용자 `tick` → `highlight_id = null` 행 하나, `todayReview: null`, 그날 문장을 남기고 다시 `tick` → 행은 그대로 하나, 여전히 null
  - V4 (P-RVW-03) `dismissed` 문장과 지운 문장만 있음 → null 행 / 그 밖에 `confirmed` 하나 → 그 문장
  - V5 (위험: 권한) A 사용자의 문장 2개, B 사용자의 문장 1개 → B의 오늘 행은 B의 문장, A의 문장은 B의 후보에 없음
  - V6 (P-RVW-03) 알림을 끈 사용자도 `tick` 뒤 오늘 행이 있고 날마다 다음 문장으로 넘어감
- 같은 날 한 번 (위험: 동시성)
  - V7 (위험: 동시성) 같은 사용자에게 `tick` 두 개와 `GET /library` 두 개를 동시에 → 그날 행 1개, 네 응답의 `reviewId` 같음 / 대조: 다음 날 → 새 행 1개
  - V8 (위험: 시간) 11/4 23:59 KST `tick` → 행 `review_date` 11/4 / 11/5 00:00 KST(UTC 11/4 15:00) `tick` → 11/5 행. UTC로는 같은 11/4 안에서 행 둘
  - V9 (위험: 시간) `America/New_York` 사용자, UTC 11/5 03:00(현지 11/4 22:00) → `review_date` 11/4 / 대조: 같은 시각 `Asia/Seoul` 사용자 → 11/5
  - V10 (위험: 시간) 11/4·11/5 행이 있는 서울 사용자가 시간대를 `America/New_York`(현지 11/4)으로 바꾸고 `GET /library` → `reviewId`가 11/4 행 것, 행 수 그대로 2
  - V44 (위험: 시간) 11/5 행만 있는 서울 사용자가 `America/New_York`(현지 11/4)으로 바꾸고 `GET /library` → 11/4 행이 새로 생기고 11/5 행도 그대로, 행 2
  - V45 (위험: 시간) 현지 11/4 행이 있는 뉴욕 사용자가 `Asia/Seoul`로 바꾸고 UTC 11/5 03:00에 `GET /library` → 11/5 행이 새로 생기고 `reviewId`가 11/4 행과 다름 / 대조: 같은 날 다시 부름 → 11/5 행 그대로, 같은 `reviewId`
- 서재 (RVW-04)
  - V11 (RVW-04) 오늘 행이 A → `todayReview`의 `reviewId`(`rv_`), `highlight.id`·`text`(고친 글이면 고친 글)·`bookTitle`·`page`·`savedAt`
  - V12 (RVW-04) 알림 끈 사용자 → 같은 모양으로 나옴 / 켠 사용자와 같은 규칙
  - V13 (RVW-04) `tick` 전에 `GET /library` → 그 자리에서 행을 만들고 `todayReview`가 있음, 뒤의 `tick`은 새 행을 만들지 않음
  - V14 (P-RVW-03) 오늘 문장 A를 `DELETE /highlights/{A}` → `todayReview: null`, 행은 남고 다시 `tick`해도 다른 문장으로 바뀌지 않음 / 대조: 지우지 않은 문장 B를 지움 → `todayReview`는 A 그대로
  - V53 (P-RVW-03) 오늘 문장 A의 `review_status`를 `dismissed`로 바꿈(DB) → `todayReview: null`, 21:00 요청 0 / 대조: `confirmed`로 되돌림 → 다시 A
  - V15 (P-RVW-03) 오늘 문장의 책을 `DELETE /books/{id}` → 행의 `highlight_id` null, `todayReview: null`, 다시 `tick`해도 행 하나
  - V16 (위험: 권한) A가 `GET /library` → A의 오늘 문장만, B의 `reviewId`·문장이 응답에 없음
- 보내기 (RVW-01)
  - V17 (RVW-01) 알림 켬, 기기 1대, 20:59 `tick` → 가짜 APNs 요청 0 / 21:00 → 1번, 경로 `/3/device/<토큰>`, 헤더 `apns-topic`·`apns-push-type: alert`·`apns-priority: 10`·`apns-collapse-id: <reviewId>`, `apns-expiration` = 22:00 KST epoch 초 / 21:01 다시 `tick` → 더 안 감, 행 `sent`, `push_sent_at` 있음
  - V18 (RVW-01) 인증 헤더 → ES256 JWT, `kid` = key-id, `iss` = team-id, 가짜 서버가 테스트 공개키로 서명 확인 통과 / 대조: 10분 뒤 다른 사용자에게 보냄 → 같은 토큰 / 51분 뒤 다른 사용자에게 보냄 → 새 토큰(`iat` 다름)
  - V19 (RVW-01) 알림 끈 사용자 21:00 `tick` → 요청 0, 행 `pending` / 21:30에 켬 → 다음 `tick`에 1번
  - V20 (P-RVW-04) 서버가 21:00~22:00 동안 `tick`을 안 함, 22:00에 `tick` → 요청 0, 행 `pending` / 대조: 21:59 → 1번
  - V21 (RVW-01) `reviewTime` `08:30` 사용자 → 08:30에 보냄, 21:00에는 안 보냄
  - V46 (RVW-01) `America/New_York`, 알림 21:00, 11/10 → UTC 11/11 02:00(현지 21:00)에 1번 / 대조: UTC 11/10 12:00(서울 21:00) → 0번
  - V47 (위험: 시간) `America/New_York`, 알림 `02:30`, 서머타임 시작일 2027-03-14 → 현지 02:30~03:29 동안 0번, 03:30에 1번 / 대조: 다음 날 → 02:30에 1번
  - V48 (위험: 권한) A와 B가 기기 1대씩, A만 알림 켬 → 요청은 A의 토큰 경로로만 1번, B의 토큰 경로 0번
  - V22 (RVW-01) 문장 없는 사용자(null 행) 21:00 → 요청 0 / 오늘 문장을 지운 사용자 → 요청 0
  - V23 (RVW-01) 기기 0대 → 요청 0, 행 `no_device` / 대조: 기기 2대 → 요청 2번, `sent`
  - V24 (P-RVW-02) 같은 날 `tick` 10번 → 요청은 기기마다 1번
- 중복 막기 (위험: 중복, ADR 0026)
  - V25 (위험: 중복) 21:00에 `tick` 둘을 동시에(서버 두 대 흉내) → 기기마다 요청 1번, `push_attempts` 1
  - V26 (위험: 중복) 가짜 APNs가 늦게 답하는 동안 다른 `tick` → 그 행을 다시 집지 않음(요청 1번)
  - V27 (위험: 중복) 선점 뒤 보내기 전에 죽은 것처럼 행을 `sending`으로 둠 → 뒤의 `tick`은 보내지 않음(최대 한 번)
  - V28 (P-RVW-05) 가짜 APNs가 503 → 행 `pending`, `push_attempts` 1 / 다음 `tick`에 200 → `sent`, 요청 모두 2번 / 503 세 번 → `failed`, 요청 3번, 네 번째 `tick`은 요청 0
  - V29 (P-RVW-05) 가짜 APNs가 시간 초과보다 늦게 답함 → `sent`, 다시 보내지 않음
  - V30 (RVW-01) 410 `Unregistered` → 그 기기 행이 지워짐, 행 `failed` / 기기 2대 중 하나만 410 → 그 기기만 지워지고 `sent` / 대조: 503 기기 → 지워지지 않음
  - V31 (RVW-01) 403 `InvalidProviderToken` → `failed`, 기기 행은 남음
  - V49 (P-RVW-05) 429 → `pending`, 기기 행 남음 / 500 → `pending` / 연결 실패(가짜 서버를 닫음) → `pending`, 셋 다 `push_attempts` 1
  - V50 (RVW-01) 400 `BadDeviceToken` → 그 기기 행만 지워짐 / 400 `DeviceTokenNotForTopic` → 그 기기 행만 지워짐 / 대조: 같은 사용자의 다른 기기(200) → 남고 `sent`
  - V51 (P-RVW-05) 기기 2대, 한 대 200 + 한 대 503 → `sent`, 요청 합 2번, 다음 `tick` 요청 0
  - V52 (P-RVW-04) 21:00에 503 → `pending`, 22:00 이후 `tick` → 요청 0, 행 `pending` / 대조: 21:01 `tick` → 다시 보냄
- 본문 (RVW-02, 위험: 데이터노출)
  - V32 (RVW-01) 보통 → 본문 `aps.alert.title` "예전에 먹은 문장, 다시 꺼내 볼까요?", `aps.alert.body` = 오늘 문장(고친 글이면 고친 글), `reviewId`·`highlightId` 공개 ID
  - V33 (RVW-02) `hidePreview: true` → `aps.alert.title` "오늘의 문장이 도착했어요", `body` 칸 없음, 요청 본문 어디에도 문장 글자가 없음 / 대조: 숨김을 끔 → 본문에 문장
  - V34 (P-RVW-06) 150자 문장 → 그대로 / 151자 → 앞 150자 + `…` / 2000자 → 앞 150자 + `…`, 요청 본문 4096바이트 이하
  - V35 (RVW-03) 푸시의 `highlightId`로 `GET /highlights/{id}` → 200, 같은 문장
  - V36 (위험: 데이터노출) 보내기 성공·503·410·시간 초과를 모두 거친 로그 → 문장 글자, 푸시 토큰, JWT가 한 번도 없음 / 대조: `reviewId`는 있음
  - V37 (위험: 데이터노출) `reviews` 표의 칸에 문장 글이 없음(칸 목록 확인)
- 흉내 (위험: 외부호출)
  - V38 (RVW-01) APNs 키가 빈 설정으로 띄움 → 서버가 뜨고, 21:00 `tick` 뒤 행 `sent`, 가짜 APNs 요청 0, 로그에 `reviewId`만
  - V39 (RVW-01) `APNS_ENVIRONMENT=production` → base-url `https://api.push.apple.com` / 그 밖 → sandbox 주소
- 계정
  - V40 (RVW-01) 계정을 지운 사용자 → `tick` 뒤 새 행 없음, 요청 0 / 대조: 다른 사용자는 그대로 받음
  - V41 (RVW-01) 사용자 3명 중 한 명의 처리에서 예외(가짜 `Highlights`가 던짐) → 나머지 둘은 행과 푸시가 생김
  - V54 (P-DATA-01) `users` 행을 DB에서 지움 → 그 사용자의 `reviews` 행이 없음(cascade) / 대조: 다른 사용자의 행은 남음
  - V42 (RVW-01) `batch-size` 2, 사용자 5명 → `tick` 한 번에 다섯 모두 행
- 모듈
  - V43 모듈 경계: reminder → user·highlight, library → reminder 방향만. user·highlight는 reminder를 모름(ADR 0008 검사)

## Deferred

- `review_opened` 이벤트와 `POST /events`: 이벤트 수집 기능. 복습 오픈율(`metrics.md`)은 그때 센다.
- 사용자가 많아지면 1분마다 전부를 훑지 않고 "다음 할 일 시각"으로 좁히기
- `reviews`의 null 행·오래된 행 정리, 계정 완전 삭제 작업(P-DATA-01, 각 모듈 공통)
- 시간대를 바꾼 날 두 번 가는 것을 막기
- 알림 문구는 `design/design-system.md`로 옮길지: 지금은 옛 기획 문구 그대로 서버가 둔다
