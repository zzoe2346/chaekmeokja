# Spec: 계정을 지우면 7일 안에 그 계정의 데이터를 모두 지우기

intent: [intent.md](intent.md) · previous: [`2026-11-04-user-settings`](../2026-11-04-user-settings/spec.md) "DELETE /me"
depends: none
roadmap: 2
linear: SEO-90

## Design

API는 바뀌지 않는다. `DELETE /me`(SET-05)는 지금처럼 `deleted_at`을 찍고 202를 돌려준다. 그 뒤를 서버 예약 작업이 맡는다.

### 흐름

1. user의 예약 작업(`AccountPurgeSchedule`)이 `chaekmeokja.account-purge.interval`마다 `AccountPurger.purge()`를 부른다.
2. `purge()`는 `deleted_at <= now - account-purge-after`인 계정을 `deleted_at, id` 순으로 최대 `batch-size`개 고른다.
3. 계정마다 트랜잭션 하나:
   1. `SELECT … FROM users WHERE id = ? AND deleted_at IS NOT NULL FOR UPDATE SKIP LOCKED`. 못 잡으면 건너뛴다(다른 서버가 지우는 중).
   2. user가 `AccountPurging(userId)`를 동기 이벤트로 낸다(`BookDeleted`와 같은 방식, `@EventListener`).
   3. 받는 모듈이 같은 트랜잭션에서 자기 행을 지운다(아래 표).
   4. user가 `user_agreements`, `devices`, 마지막으로 `users` 행을 지운다.
4. 한 계정에서 예외가 나면 그 트랜잭션만 되돌리고, 예외 종류와 내부 사용자 ID만 로그에 남기고 다음 계정으로 간다. 다음 실행에서 다시 고른다.
5. 끝에 `deleted_at <= now - account-purge-within`인데 남은 계정 수를 센다. 0보다 크면 ERROR 로그 `account purge overdue count=<n>`.
6. 사진 파일은 3에서 `storage_deletions`에 들어가고, 이미 있는 `StorageDeletionJob`(5분마다)이 저장소에서 지운다.

### 지우는 곳 (Flyway V1~V13 전체에서 `user_id`가 있거나 그 행에 매달린 표)

| 모듈 | 받는 것 | 지우는 표 | 어떻게 |
| --- | --- | --- | --- |
| book | `AccountPurging` | `books` | 그 계정의 책마다 지금 책 삭제(LIB-05)와 같게: 책 행을 잠그고 `BookDeleted`를 낸 뒤 지운다 |
| session | `BookDeleted` (있음) | `reading_sessions` | 만료 세션을 닫고, `SessionsDeleting`을 낸 뒤 지운다 |
| photo | `SessionsDeleting` (있음) | `page_images`, `processing_jobs`(analyze), `storage_deletions`에 넣기. `page_sentences`·`review_drafts`·`highlights`·`processing_jobs`(embed)·`action_sources`는 `ON DELETE CASCADE` | 있음 |
| action | `SessionsDeleting` (있음) | `action_items`, `action_suggestion_states`, `action_sources` | 있음 |
| highlight | `AccountPurging` | `ai_correction_usage`, 남은 `highlights`(위에서 거의 다 지워짐) | `user_id`로 |
| reminder | `AccountPurging` | `reviews` | `user_id`로 |
| event | `AccountPurging` | `idempotency_keys` | `user_id`로 |
| auth | `AccountPurging` | `refresh_tokens`, `auth_providers`(요청 때 지웠지만 남은 것) | `user_id`로 |
| user | (내는 쪽) | `user_agreements`, `devices`, `users` | 이벤트 뒤에 |

- 지우지 않는 것: `account_deletion_reasons`(사용자 ID가 없다), `storage_deletions`(키만 있고 작업이 지운다), `event_publication`(Modulith 기록. 내부 숫자 ID만 있고 사용자 행이 사라지면 가리킬 곳이 없다).
- 빠진 표가 있으면 `users` 삭제가 외래 키에 걸려 그 계정 트랜잭션이 모두 되돌려진다. 반쯤 지운 채 남지 않는다.

### 이벤트

```java
package com.chaekmeokja.user;
/** 지운 계정의 데이터를 완전히 지운다(P-DATA-01). 동기, users 행을 잠근 뒤 같은 트랜잭션에서 나간다. 실패하면 계정 전체가 되돌려진다 */
public record AccountPurging(long userId) {}
```

### 설정 (`application.yml`)

| 이름 | 값 | 앱에 | 근거 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.account-purge-within` | `7d` | 아니오 | P-DATA-01. 넘긴 계정을 로그로 알린다 |
| `chaekmeokja.policies.account-purge-after` | `1d` | 아니오 | 지운 뒤 이만큼 기다렸다 지운다. `session-auto-end-after`(6h)와 `photo-upload-url-ttl`(10m) 이상, `account-purge-within`보다 작아야 한다. 아니면 서버가 뜨지 않는다 |
| `chaekmeokja.account-purge.interval` | `1h` | 아니오 | 예약 작업 주기 |
| `chaekmeokja.account-purge.batch-size` | `20` | 아니오 | 한 번에 지우는 계정 수 |
| `chaekmeokja.account-purge.enabled` | `true` | 아니오 | 테스트가 `false`로 끄고 직접 부른다(`reminder.tick-enabled`와 같다) |

### 같이 고칠 문서

- `common/data-model.md` "계정 삭제" 줄: 사용자 행을 지우는 예약 작업과 지우는 표

### 이미 나간 앱

- 나간 앱이 없다. API는 그대로다.

## Decisions

<!-- 읽음: server/src/main/resources/db/migration V1~V13 (지울 표 찾기), book·session·photo·action 삭제 리스너 (책 삭제 경로 다시 쓰기), StorageDeletionJob (저장소 파일), ReminderSchedule·ReminderTicks (예약 작업과 테스트), Lib05StorageDeletionJobTest (저장소 확인), docs/dev/risk.md, docs/dev/testing.md -->

- 사람에게 묻지 않고 정한 이유: 이 폴더는 코디네이터 세션이 사람이 정한 범위("7일 안에 완전 삭제", 출시를 막음)로 맡긴 일이고, 새 인프라·유료·새 외부 서비스가 없다. 위험 결정은 모두 추천대로 정하고 `(위험: …, 묻지 않음)`을 붙였다.
- 모듈 사이 지우기: user가 동기 이벤트 `AccountPurging`을 내고 데이터를 가진 모듈이 받는다. 버린 것: 모듈마다 자기 예약 작업이 `UserAccounts`로 지운 계정을 찾기(user-settings spec의 처음 생각). 지우는 순서(사진 → 세션 → 책 → 사용자)를 외래 키 실패로 맞추게 되고, 사용자 행을 언제 지울지 정할 곳이 없다. user는 다른 기능 모듈을 모르고, 받는 모듈이 이미 user를 안다(순환 없음). event 모듈은 이번에 처음 user를 안다.
- 책·세션·사진·해보기는 이미 있는 책 삭제 경로(`BookDeleted` → `SessionsDeleting`)를 다시 쓴다. 새로 쓰면 같은 지우기가 두 벌이 되어 한쪽만 고쳐진다.
- 한 계정을 한 트랜잭션에서 모두 지우거나 하나도 지우지 않는다. 실패하면 다음 실행이 처음부터 다시 한다. 버린 것: 모듈마다 따로 커밋하고 진행 표를 두기. 계정 하나의 행은 많지 않고(사진은 세션당 50장), 표가 하나 더 생긴다 (위험: 부분실패, 묻지 않음)
- 저장소 파일은 트랜잭션 안에서 지우지 않고 `storage_deletions`에 넣는다. DB가 되돌려지면 넣은 줄도 되돌려지고, 파일 지우기는 다시 해도 같다(사진 촬영 spec과 같다) (위험: 외부호출, 묻지 않음)
- 서버 여러 대: 사용자 행 `FOR UPDATE SKIP LOCKED`로 한 계정은 한 서버만 지운다. ShedLock 같은 새 의존성을 두지 않는다 (위험: 시간, 묻지 않음)
- 바로 지우지 않고 `account-purge-after`(1d)를 기다린다. 열린 세션이 자동 종료되고(책 삭제 경로는 안 끝난 세션이 있으면 409로 멈춘다), 나간 업로드 주소가 만료되고, 워커가 잡은 작업이 끝날 시간이다. 7일과의 차이는 실패를 다시 시도할 여유다 (위험: 시간, 묻지 않음)
- `account-purge-within`은 지우는 시각이 아니라 기한이다. 넘긴 계정을 ERROR 로그로 알린다. 지우는 시각을 7일에 맞추면 한 번만 실패해도 기한을 넘긴다.
- 설정이 맞지 않으면(`after >= within`, `after < session-auto-end-after`, `after < photo-upload-url-ttl`) 서버가 뜨지 않는다. 잘못된 설정으로 열린 세션 때문에 계속 실패하거나 기한을 넘기는 것보다 낫다.
- 로그: 실패는 예외 종류와 내부 사용자 ID(bigint)만. 이메일, 문장, `public_id`는 남기지 않는다(루트 규칙).
- 워커: 지운 사진을 분석 중이던 작업은 행이 사라져 워커의 쓰기가 0행이 되고 버려진다(ADR 0011·0012, 책 삭제와 같다). 워커 코드는 바꾸지 않는다.
- 표 스키마는 바꾸지 않는다. 마이그레이션이 없다.
- 고칠 머지된 테스트: 없음. 머지된 `Set05DeleteAccountTest`·`Rvw01PushSendTest`는 `purge()`를 부르지 않고, 테스트 바탕은 예약을 끈다(Verify 머리말)
- Dependencies: none

## Verify

인수 테스트는 `acceptance/accountpurge/`. 예약은 `AcceptanceTest`에 `chaekmeokja.account-purge.enabled=false` 한 줄을 더해 끄고(있던 테스트 컨텍스트에서 지운 계정 행이 사라지지 않게), 테스트가 지원 도우미로 `AccountPurger.purge()`를 부른다(`ReminderTicks`처럼 이름으로 찾는다). 시계는 `TestClock`.

- V1 (SET-05) 모든 표에 행이 있는 계정 A(책, 끝난 세션, 사진 2장과 분석 작업, 페이지 문장, 임시 저장, 문장, 해보기와 출처, 제안 상태, 오늘의 복습, AI 교정 횟수, 멱등성 장부, 기기, 동의 기록, 리프레시 토큰)를 지우고 시계를 7일 움직여 `purge()` → A의 `users` 행 0, `user_id`가 A인 행이 위 "지우는 곳" 표의 모든 표에서 0, A의 사진·문장·해보기 ID로 `page_sentences`·`review_drafts`·`processing_jobs`·`action_sources` 0 / 같은 데이터를 가진 지우지 않은 계정 B는 표마다 행 수가 그대로
- V2 (SET-05) V1 뒤 파일 지우기 작업이 돌면(테스트 설정은 짧은 주기) → A의 사진 파일 2개가 저장소에 없음 / B의 사진 파일은 있음
- V3 (P-DATA-01) A는 시계를 움직이기 `1d - 1s` 전에, C는 `1d` 전에 지운 상태로 `purge()` → C의 행이 모두 없음 / A와 지우지 않은 B의 `users` 행과 책이 남아 있음. 시계를 1초 더 움직여 `purge()` → A도 없음, B는 그대로
- V4 (P-DATA-01) 열린 세션(사진 1장)이 있는 채로 계정을 지우고 시계를 1일 움직여 `purge()` → 그 계정의 행이 모두 없음 (열린 세션 때문에 409로 멈추지 않음)
- V5 (P-DATA-01) 지운 계정 A·C 중 A의 `reading_sessions` 삭제가 실패하게 하고(테스트 DB 트리거) `purge()` → A의 `users`·`books`·`reading_sessions`·`page_images` 행 수와 `storage_deletions`의 A 사진 키 0줄이 실행 전과 같음, C는 모두 지워짐 / 트리거를 지우고 다시 `purge()` → A도 모두 지워짐
- V6 (P-DATA-01) 지운 계정 A·C에서 테스트가 다른 연결로 A의 `users` 행을 `FOR UPDATE`로 잡은 채 `purge()` → 기다리지 않고 끝남(5초 안), C는 지워짐, A는 그대로 / 잡은 것을 놓고 `purge()` → A도 지워짐. 그리고 지운 계정 셋에서 `purge()`를 두 스레드로 동시에 → 둘 다 예외 없음, 세 계정 모두 지워짐, 각 사진 키가 `storage_deletions`에 정확히 한 줄
- V7 (P-DATA-01) `account-purge-within` 7일을 넘겨 남은 계정이 있으면(V5처럼 실패하게 하고 시계를 8일) `purge()` → ERROR 로그 `account purge overdue count=1` / 7일 안이면 그 로그가 없음
- V8 (P-DATA-01) V5의 실패 로그: WARN 이상 줄이 하나이고 그 줄에 트리거 예외의 종류 이름과 A의 내부 숫자 ID가 있음 / V5·V7의 로그 어디에도 이메일, `us_` 사용자 ID, 문장 본문이 없음
- V9 (P-DATA-01) 설정 `account-purge-after=7d`·`account-purge-within=7d` → 서버가 뜨지 않음 / `after=5h`(`session-auto-end-after` 6h보다 작음) → 뜨지 않음 / `after=5m`(`photo-upload-url-ttl` 10m보다 작음, `session-auto-end-after=1m`로 낮춘 채) → 뜨지 않음 / `after=6h`(같음) → 뜸 / 기본 설정은 뜸
- V10 (SET-05) 모듈 방향: user는 book·session·photo·highlight·action·reminder·event·auth를 모르고, book·highlight·reminder·event·auth는 user를 안다(`UserModuleDirectionTest`). 있던 `*ModuleDirectionTest`(Action·Highlight·Photo·Reminder·Review·Session)는 그대로 통과 (지금도 맞음: 있던 방향 테스트는 구현 전에도 통과한다)
- V11 (P-DATA-01) `batch-size=2`로 지운 계정 셋(지운 순 A·B·C)에서 `purge()` 한 번 → A·B만 지워지고 C의 `users` 행 남음 / 다시 `purge()` → C도 없음
- V12 (P-DATA-01) 지운 계정 A의 `analyze_photo` 작업이 `processing`(워커가 임대 중, `locked_until` 미래)이고 문장의 `embed_highlight` 작업이 `queued`인 채로 `purge()` → A의 `processing_jobs` 0행, `users` 행 0 / 지우지 않은 B의 `processing` 작업은 그대로

## Deferred

- 클라이언트 이벤트 표(`docs/common/events.md`): 그 표를 만드는 폴더가 `AccountPurging`을 받아 지운다
- 7일을 넘긴 계정의 알림을 로그보다 강하게(알림 채널): 운영 모니터링을 정할 때
- `event_publication`의 완료된 기록 정리: Modulith 설정 일이고 사용자 데이터가 아니다
- 백업·로그 보관 기간: 운영 설정 일
