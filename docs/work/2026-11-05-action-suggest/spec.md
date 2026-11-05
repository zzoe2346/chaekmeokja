# Spec: 해보기 제안·저장·목록

intent: [intent.md](intent.md) · previous: 옛 기획 [`2026-10-30-action`](../2026-10-30-action/spec.md)의 ACT-01~07·MY-06~09·P-ACT-01~03
depends: 2026-11-05-review-look-back (`highlights`, `review_completed_at`, `Highlights`, event의 `Idempotency`를 만든다), 2026-11-05-photo-capture (`SessionsDeleting` 이벤트, `photo_count`, 사진의 `page_number`를 만든다)
roadmap: 6

이 폴더가 ACT·MY-06~09의 기준 문서다. 화면 규칙(체크, 취소선, 밀어서 삭제, 실행 취소 표시 시간)은 옛 기획 그대로 앱 몫이다. 제안 동시성은 [ADR 0014](../../dev/decisions/0014-action-suggestion-concurrency.md), 멱등성은 [ADR 0010](../../dev/decisions/0010-idempotency.md).

## Design

### 흐름

```
review/complete → next: action
앱 ── POST /sessions/{id}/action-suggestions ──▶ 상태 선점(트랜잭션 A) → LLM(트랜잭션 밖, 10초) → 저장(트랜잭션 B, 시도 번호 확인)
앱 ── POST …/regenerate { keepIds } ──▶ 같은 선점·저장, 고르지 않은 것만 replaced
앱 ── POST …/finish (Idempotency-Key) ──▶ 고른 것 todo, 나머지 dismissed
앱 ── GET /sessions/{id}/summary ──▶ S11
S14·S18 ── GET·PATCH·DELETE /actions, POST /actions/{id}/restore
```

### 제안 상태 (세션 하나, `action_suggestion_states`)

| `status` | 뜻 |
| --- | --- |
| (행 없음) · `none` | 아직 없거나 마지막 시도가 실패함 |
| `generating` | 한 요청이 LLM을 부르는 중. `attempt`가 그 요청의 번호 |
| `generated` | `proposed` 제안이 있음. 고르는 중 |
| `finished` | finish를 마침 |

- **선점**(트랜잭션 A, ADR 0014):
  - 행이 없으면 넣는다(`ON CONFLICT DO NOTHING`).
  - 조건부 UPDATE로 `generating`, `attempt = attempt + 1`, `generating_started_at = 지금`, `llm_calls_used + 1`을 쓴다.
  - 첫 제안은 `status = 'none'`이거나 `generating`이 오래됐을 때(`generating_started_at <= 지금 − action-generating-stale-after`, 30초)만 바꾼다. 다시 제안은 `status = 'generated'`일 때만 바꾼다.
  - 바꾸지 못하면 행을 다시 읽어 아래 표대로 답한다.
- **LLM 호출**: 트랜잭션 밖. 제한 시간 `action-llm-timeout`(10초), SDK 재시도 0번.
- **저장**(트랜잭션 B): 제안 행을 쓰고 상태를 `generated`로 바꾼다. 조건은 `WHERE attempt = 내 번호 AND status = 'generating'`이다. 0행이면(늦게 깨어난 요청) 롤백하고, 다시 읽은 상태로 답한다.
- **실패**: 시간 초과, 오류, 쓸 만한 제안 0개. 같은 조건으로 상태를 되돌린다. 첫 제안은 `none`, 다시 제안은 `generated`로 간다. 그다음 `503 ACTION_UNAVAILABLE`. 다시 제안 횟수는 줄지 않는다(D16).
- **상한**: `llm_calls_used`가 `action-llm-calls-max`(6) 이상이면 선점하지 않고, LLM을 부르지 않은 채 `503 ACTION_UNAVAILABLE`.

### POST /sessions/{sessionId}/action-suggestions (ACT-01·04·07)

```json
// 200
{ "status": "proposed",
  "suggestions": [ { "suggestionId": "ac_...", "content": "…", "sources": [ { "highlightId": "hl_...", "text": "…", "bookTitle": "…", "page": 171 } ] } ],
  "regenerationsLeft": 3 }
```

- 남의 세션·없는 세션은 `404 NOT_FOUND`.
- 되짚어 보기를 마치지 않은 세션(`review_completed_at` 없음)은 `409 INVALID_STATE`.
- 이 세션의 `confirmed` 문장이 0개면 `409 NO_HIGHLIGHTS`. 지운 문장은 세지 않는다.
- 상태에 따라:

| 상태 | 응답 |
| --- | --- |
| `generated` | 저장된 `proposed` 제안 그대로(LLM 안 부름, ACT-07) |
| `finished` | `status: "finished"`, 이 세션의 `todo`·`done`·`dismissed` 제안. 제안마다 `"result"`(그 상태)를 붙임. 지운 것은 뺌 |
| `generating`(30초 안) | `409 SUGGESTION_IN_PROGRESS` |
| `none`·오래된 `generating` | 선점 → LLM → 저장 → 위 모양 `200` |

- `suggestions`는 `slot` 순이다. `sources`는 근거 문장을 그 세션의 문장 순서(`highlightIds` 순)대로 준다. `text`는 고친 글(`edited_text`)이 있으면 그것이다.
- `regenerationsLeft` = `max-regenerations`(3) − `regenerations_used`.

### LLM 입력과 검증 (P-ACT-01·03)

- 입력은 이 세션의 `confirmed` 문장을 순서대로 최대 `action-source-input-max`(30)개 준다. 문장마다 내부 ID 대신 `S1`… 같은 번호를 붙인다. 다시 제안이면 남긴 제안 문구도 함께 줘서 겹치지 않게 한다.
- 요청 수는 첫 제안이면 3개, 다시 제안이면 `3 − keepIds 수`개까지다. 억지로 채우지 말라고 지시한다.
- 응답은 JSON(`[{ content, sources: ["S1"] }]`)으로 받고 서버가 검증한다. 맞지 않는 제안은 버린다.
  - `content`: 앞뒤 공백을 지우고 1~200자(`action-content-max-length`)
  - `sources`: 1~3개, 서로 다름, 준 번호 안에서만
  - 요청 수를 넘는 것은 뒤를 버린다
- 남은 제안이 0개면 실패로 본다(위 "실패").
- 문장 글과 LLM 응답 글은 로그에 남기지 않는다. 남기는 것: 세션 ID, 시도 번호, 토큰 수, 지연, 성공 여부.

### POST /sessions/{sessionId}/action-suggestions/regenerate (ACT-02, P-ACT-02)

`{ "keepIds": ["ac_..."] }` → `200`, POST와 같은 모양.

- 검사 순서:
  1. 세션 검사(위와 같음)
  2. 상태: `generating`이면 `409 SUGGESTION_IN_PROGRESS`, `none`·`finished`면 `409 INVALID_STATE`
  3. `regenerations_used ≥ 3`이면 `409 REGENERATE_LIMIT`
  4. `keepIds`가 이 세션의 지금 `proposed` 제안이 아니거나, 중복이거나, 바꿀 제안이 남지 않으면(모두 남김) `422 VALIDATION_FAILED`
  5. 상한(503)
- 저장 트랜잭션:
  - `keepIds`에 없는 `proposed`를 `replaced`로 바꾼다.
  - 새 제안을 빈 `slot`에 `proposed`로 넣는다.
  - `regenerations_used + 1`, 상태를 `generated`로.
- 새 제안이 요청 수보다 적어도 그대로 둔다(억지로 채우지 않음).

### POST /sessions/{sessionId}/action-suggestions/finish (ACT-02·03)

`Idempotency-Key` 필수. `{ "accept": [ { "suggestionId": "ac_...", "content": "고친 문구" }, { "suggestionId": "ac_..." } ] }` → `201 { "actions": [ { "id", "content", "status": "todo" } ] }`

- **장부**는 review 완료와 같다(ADR 0010, event의 `Idempotency`). 엔드포인트 이름은 `action-finish`, 지문은 `sessionId` + 본문의 해시다. 같은 키에 다른 본문이면 `422 IDEMPOTENCY_KEY_REUSED`.
- **처리 트랜잭션**:
  1. 세션 검사, 상태 행 `FOR UPDATE`
  2. 상태에 따라:
     - `finished`면 이 세션의 저장된 해보기(`todo`·`done`, 지운 것 빼고)로 같은 모양을 다시 만들어 `201`(ADR 0010 7번)
     - `generating`이면 `409 SUGGESTION_IN_PROGRESS`
     - `none`이면 `409 INVALID_STATE`
  3. `accept` 검사. 어긋나면 `422 VALIDATION_FAILED`:
     - 최대 3개, `suggestionId`가 서로 다르고 모두 지금 `proposed`
     - `content`는 있으면 앞뒤 공백을 지우고 1~200자
  4. 고른 것은 `todo`, `saved_at = 지금`. `content`가 오면 바꾸고, `original_content`는 LLM 문구 그대로 둔다. 고르지 않은 `proposed`는 `dismissed`. 상태는 `finished`.
- `accept: []`는 넘기기다. 모두 `dismissed`, 응답 `actions: []`.
- `actions`는 `slot` 순이다.

### GET /sessions/{sessionId}/summary (ACT-05·06)

`{ "readSeconds": 3480, "photoCount": 4, "savedCount": 3, "actions": [ { "id": "ac_...", "content": "…" } ], "askNotification": true }`

- 남의 세션은 `404`, 열린 세션은 `409 INVALID_STATE`. 사진 없이 끝난 세션과 `reviewing` 세션도 답한다(`savedCount: 0`).
- `readSeconds`·`photoCount`는 세션 값이다.
- `savedCount`는 이 세션의 `confirmed` 문장 수(지운 것 빼고)다.
- `actions`는 이 세션의 `todo`·`done`(지운 것 빼고)이고 `slot` 순이다.
- `askNotification`은 셋이 모두 맞을 때만 `true`다:
  - `savedCount > 0`
  - 이 세션이 그 사용자가 처음 `confirmed` 문장을 만든 세션(지운 문장도 셈)
  - `notificationAsked: false`

  앱이 물은 뒤 `PATCH /me/settings`로 `notificationAsked`를 바꾸는 것은 settings 그대로다.

### GET /actions · GET /actions/{actionId} (MY-06·07)

- 목록: `?status=todo|done`(기본 `todo`), `bookId`, `cursor`, `limit`(공통 페이지네이션, 최대 50).
  - `todo`는 `saved_at` 내림차순, `done`은 `done_at` 내림차순. 같으면 `id` 내림차순.
  - 저장한 해보기(`todo`·`done`)만 준다. 지운 것은 뺀다.
  - `counts: { "todo": n, "done": m }`도 준다. `bookId`가 있으면 그 책 안에서 센다.
  - 남의 책·없는 `bookId`는 `404`, 다른 `status` 값은 `422 VALIDATION_FAILED`.
  - 항목 모양은 상세와 같다.
- 상세: `{ "id", "content", "status", "savedAt", "doneAt", "sources": [ { "highlightId", "text", "bookTitle", "page" } ] }`. 남의 것, 저장하지 않은 제안(`proposed`·`dismissed`·`replaced`), 지운 것은 `404`.

### PATCH /actions/{actionId} (MY-06·08)

`{ "content": "…" }`, `{ "status": "done" | "todo" }`, 또는 둘 다 → `200`, 상세 모양.

- 칸이 하나도 없거나, `status`가 `done`·`todo` 밖이거나, 문구가 공백만이거나 201자면 `422 VALIDATION_FAILED`. `original_content`는 그대로 둔다.
- `done`으로 바꾸면 `done_at = 지금`이고, `todo`로 바꾸면 `null`이다. 이미 그 상태면 바꾸지 않는다(`done_at` 그대로).
- 대상과 404는 상세와 같다.

### DELETE /actions/{actionId} · POST /actions/{actionId}/restore (MY-09)

- DELETE:
  - `204`, `deleted_at = 지금`. 목록·상세·요약·`actionCount`에서 바로 빠진다.
  - 이미 지웠으면 `204`이고 `deleted_at`은 그대로다.
  - 출처 문장은 건드리지 않는다.
- restore:
  - `deleted_at > 지금 − action-restore-seconds`(600초)면 `deleted_at = null`, `200` 상세 모양
  - 그보다 오래됐으면 `410 RESTORE_EXPIRED`
  - 지우지 않은 것이면 `200`이고 바꾸지 않는다
- 남의 것, 저장하지 않은 제안은 둘 다 `404`.

### 다른 모듈에 채우는 것

- **`GET /library` `pending`**(ACT-07):
  - action이 `Actions.pending(userId, limit)`·`pendingCount(userId)`를 낸다. 상태가 `generated`인 세션이고, `generated_at`(처음 만든 시각) 최근 순이다.
  - library는 review 줄과 합쳐 `endedAt` 내림차순으로 `library-pending-limit`(20)개를 준다. `pendingTotal`은 두 수의 합이다.
  - 한 줄: `{ "type": "action", "sessionId", "bookTitle", "suggestionCount", "endedAt" }`.
- **책 상세 `actionCount`**(LIB-04): 그 책의 저장한 해보기(`todo`·`done`) 수, 지운 것 빼고. `Actions.countForBook(userId, bookId)`.
- **책 지우기**(LIB-05): action이 `SessionsDeleting(sessionIds)`를 같은 트랜잭션의 `@EventListener`로 받는다. 그 세션들의 `action_items`·`action_sources`·`action_suggestion_states`를 지운다.

### 데이터

새 마이그레이션 `V10__action.sql` (review의 `V9` 다음).

- `action_suggestion_states` (action)

| 칸 | 뜻 |
| --- | --- |
| `session_id` | PK, FK `reading_sessions` |
| `user_id` | FK `users` |
| `status` | `none`·`generating`·`generated`·`finished` |
| `attempt` | 0부터, 선점마다 +1 |
| `generating_started_at` | null 가능 |
| `generated_at` | 처음 `generated`가 된 시각, null 가능 |
| `regenerations_used`, `llm_calls_used` | 0부터 |
| `created_at`, `updated_at` | |

  - 인덱스 `(user_id, generated_at desc) WHERE status = 'generated'`(pending).
- `action_items` (action)

| 칸 | 뜻 |
| --- | --- |
| `id`, `public_id` | `ac_`, 유일 |
| `user_id` | FK `users` |
| `session_id` | FK `reading_sessions` |
| `book_id` | FK `books`. 세션의 책 ID 값 |
| `slot` | 1~3 |
| `status` | `proposed`·`todo`·`done`·`dismissed`·`replaced` |
| `content` | 1~200자 |
| `original_content` | LLM 문구 |
| `saved_at`, `done_at`, `deleted_at` | null 가능 |
| `created_at`, `updated_at` | |

  - 부분 유일 인덱스 `(session_id, slot) WHERE status = 'proposed'`(ADR 0014).
  - 인덱스 `(user_id, saved_at desc) WHERE status = 'todo' AND deleted_at IS NULL`, `(user_id, done_at desc) WHERE status = 'done' AND deleted_at IS NULL`, `(book_id)`.
- `action_sources` (action): PK `(action_id, highlight_id)`, `action_id` FK `ON DELETE CASCADE`, `highlight_id` FK `highlights` `ON DELETE CASCADE`, `position`(근거 순서).

### 설정

| 키 | 기본 | 앱에 | 뜻 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.max-action-suggestions` | 3 (있음) | 예 | P-ACT-03 |
| `chaekmeokja.policies.max-regenerations` | 3 (있음) | 예 | P-ACT-02 |
| `chaekmeokja.policies.action-content-max-length` | 200 (있음) | 예 | ACT-03, MY-08 |
| `chaekmeokja.policies.action-restore-seconds` | 600 (있음) | 예 | MY-09 |
| `chaekmeokja.policies.action-llm-calls-max` | 6 | 아니오 | 세션당 LLM 호출 상한(R2) |
| `chaekmeokja.policies.action-generating-stale-after` | `30s` | 아니오 | 오래된 `generating`(R3) |
| `chaekmeokja.policies.action-llm-timeout` | `10s` | 아니오 | ACT-04 |
| `chaekmeokja.policies.action-source-input-max` | 30 | 아니오 | LLM에 주는 문장 수 |
| `chaekmeokja.llm.api-key` | `${ANTHROPIC_API_KEY:}` | 아니오 | 비면 서버는 뜨고 제안은 `503` |
| `chaekmeokja.llm.action-model` | `claude-haiku-5-5` | 아니오 | R1 |

### 정책 (옛 기획에서 옮김)

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-ACT-01 | 액션 근거 | 이 세션에서 남긴 문장 중 1~3개 | 근거 없는 일반론 제안을 막는다. 세션 기준이라 범위가 흔들리지 않는다 |
| P-ACT-02 | 다시 제안 횟수 | 세션당 3회. 실패는 세지 않는다 | LLM 비용 상한과 결정 피로를 함께 막는다 |
| P-ACT-03 | 제안 개수 | 세션당 `proposed` 최대 3개, 1개 이상. 저장은 0~3개를 한 번에 | 고를 여지를 주되 억지로 채운 제안을 막는다 |
| P-ACT-04 | LLM 호출 상한 | 세션당 실제 호출 6번(실패 포함) | 실패를 세지 않는 P-ACT-02만으로는 장애 중 호출이 끝없이 는다(R2) |

### 모듈

- `action`(새 모듈):
  - 표: `action_suggestion_states`, `action_items`, `action_sources`
  - API: 위 열 개
  - `SessionsDeleting` 리스너
  - 공개: `Actions.pending`·`pendingCount`·`countForBook`
  - `ActionSuggester` 인터페이스(application)와 Anthropic 구현(infra)
- `session`: 공개 `Sessions.reviewed(userId, sessionPublicId)`를 더한다. 내부 ID, `bookId`, 상태, `review_completed_at`, `readSeconds`, `photoCount`를 주고, 남의 세션이면 404다. library용으로 `Sessions.ended(sessionIds)`(`sessionId`, `bookId`, `endedAt`)도 더한다.
- `highlight`: 공개 `Highlights.confirmedOf(sessionId)`(순서대로, 지운 것 빼고), `Highlights.refs(highlightIds)`(`publicId`, 글, `page`, `bookId`), `Highlights.firstConfirmedSessionId(userId)`를 더한다.
- `user`: 공개 `UserAccounts.notificationAsked(userId)`를 더한다.
- `library`: `pending`에 action 줄, 책 상세 `actionCount`.
- 의존: action → session·highlight·book·user·event, library → action. 거꾸로는 없다(ADR 0008 검사).

### 같이 고칠 문서

- `common/data-model.md`:
  - `READING_SESSIONS`의 `suggestion_status`·`regenerations_used`를 지우고 `ACTION_SUGGESTION_STATES`로 옮긴다
  - `ACTION_ITEMS`에 `public_id`·`user_id`·`book_id`·`saved_at`
  - `ACTION_SOURCES`에 `position`
  - 2026-11-05 독서 세션 줄의 "`regenerations_used`, `suggestion_status`는 action이 더한다"를 고친다
- `common/conventions.md`:
  - API 표의 해보기 줄을 이 폴더로
  - 해보기 `status` 줄에 제안 상태 표를 가리키기
  - 정책 `P-ACT-04`는 앱에 내려주지 않으니 `policies`는 그대로
- `common/screens.md`: S10·S11·S14·S18의 동작 기준을 이 폴더로.
- `common/events.md`: `action_*`·`llm_called` 줄에 "아직 기록하지 않음(이 폴더 Deferred)".
- `open-questions.md`: "해보기 제안을 동기로 둘지"는 그대로 둔다.
- `work/README.md`: 옛 형식 표에서 `2026-10-30-action` 줄을 지우고 옛 폴더도 지운다.
- `.env.example`: `ANTHROPIC_API_KEY=`.

### 이미 나간 앱

- 나간 앱이 없다. 옛 기획과 다른 점:
  - 응답의 `createdAt`이 `savedAt`이 된다.
  - 끝난 제안 조회에 `result`가 붙는다.
  - 깨지는 것은 없다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | ACT-01~07, MY-06~09, `pending`·`actionCount`·책 지우기 | 사람이 정함(Q1) |
| 제안 시점 | 요청 안에서 동기, 실패하면 나중에 다시 받는 길 없음(D16) | 워커 미리 만들기는 열린 질문으로 둔다. 사람이 정함(Q2) |
| 완전 삭제 | 예약 작업 없이 `deleted_at`만 | 사람이 정함(Q3) |
| 이벤트 | 기록하지 않음 | 사람이 정함(Q4) |
| [위험: 외부호출] LLM 공급자 | Anthropic 공식 Java SDK, 모델 `claude-haiku-5-5`, `ActionSuggester`로 감쌈 | OpenAI·Gemini는 장점이 같고 기준 2번에서 차이가 없다. Spring AI는 추상화가 한 겹 더 생기고 Boot 4 지원을 확인해야 한다. 사람이 정함(R1) (위험: 외부호출) |
| [위험: 자원소모] LLM 호출 상한 | 세션당 실제 호출 6번(실패 포함), 넘으면 부르지 않고 503 | 사용자별 분당 제한은 셀 곳이 필요하다. 상한 없음은 장애 중 비용이 끝없다. 사람이 정함(R2) (위험: 자원소모) |
| [위험: 동시성] 오래된 `generating` | 30초 지나면 다음 요청이 가져가고, 저장은 `attempt`가 맞을 때만 | 시간만 보면 늦은 요청을 유일 인덱스로만 막아 500이 된다. 사람이 정함(R3) (위험: 동시성) |
| 제안 동시성 | ADR 0014대로 | — |
| 제안 상태 위치 | action 소유 `action_suggestion_states` 표. ADR 0014의 "세션의 제안 상태 칸"과 뜻은 같고 자리만 다르다 | `reading_sessions`에 두면 action이 session의 표를 직접 고친다(ADR 0008 모듈 경계) |
| 멱등성 | ADR 0010대로, 장부는 event의 `Idempotency`. 지문에 본문을 넣는다 | 같은 키로 다른 선택을 보내면 첫 선택이 조용히 남는다 |
| [위험: 동시성] finish와 다시 제안 | finish는 상태 행 `FOR UPDATE`, `generating`이면 409. 다시 제안의 저장은 `attempt`·`generating` 조건 | 잠금 없이 두면 finish 직후 새 제안이 `proposed`로 남는다 (위험: 동시성, 묻지 않음) |
| [위험: 외부호출] LLM 응답 검증 | 번호(`S1`…)로 근거를 받고 서버가 문구 길이·근거 범위를 검사, 어긋난 제안은 버림 | 응답의 ID를 그대로 믿으면 남의 문장을 근거로 붙일 수 있다 (위험: 외부호출, 묻지 않음) |
| [위험: 외부호출] 트랜잭션과 LLM | 선점·저장을 두 트랜잭션으로, LLM은 밖에서. SDK 재시도 0 | 트랜잭션 안에서 부르면 연결과 잠금을 10초 잡는다. 재시도를 겹치면 지연과 비용이 곱해진다 (위험: 외부호출, 묻지 않음) |
| [위험: 자원소모] LLM 입력 크기 | 문장 최대 30개 | 사진 50장 세션의 모든 문장을 보내면 토큰이 끝없다 (위험: 자원소모, 묻지 않음) |
| [위험: 데이터노출] 로그 | 문장·제안 글은 로그에 남기지 않음, API 키는 환경 변수 | 루트 CLAUDE.md (위험: 데이터노출, 묻지 않음) |
| [위험: 데이터노출] 외부로 가는 글 | 이 세션의 남긴 문장 글만 LLM에 보낸다. 사용자 ID·이메일·책 제목은 보내지 않는다 | 제안에 필요 없는 개인정보다 (위험: 데이터노출, 묻지 않음) |
| [위험: 권한] 해보기 접근 | 모든 쿼리에 `user_id` 조건, 남의 것은 404 | 403은 있다는 사실을 알린다 (위험: 권한, 묻지 않음) |
| 키 없는 로컬 | 서버는 뜨고 제안은 503 | 키 없이도 다른 기능을 개발할 수 있어야 한다 |
| 다시 제안에서 모두 남김 | `422 VALIDATION_FAILED` | 바꿀 것 없이 LLM을 부르고 횟수를 쓴다 |
| 지운 해보기 다시 DELETE | `204`, `deleted_at` 그대로 | 앱 재시도가 실행 취소 시간을 늘리지 않게 |
| `pending` 순서 | action은 `generated_at`으로 잘라 주고 library가 `endedAt`으로 합친다 | action이 세션 표를 읽지 않는다. 각 20개를 넘을 때만 어긋날 수 있다 |
| 처음 문장 세션 | 사용자의 가장 이른 `confirmed` 문장의 세션(지운 문장 포함) | 문장을 지웠다고 다시 묻지 않는다 |
| 완료 요약 대상 | 끝난 세션이면 모두(사진 0장 포함) | 사진 없이 끝내도 S11로 간다 |

- Dependencies: `com.anthropic:anthropic-java` (LLM 호출, 공식 SDK. 비교: OpenAI·Gemini 공식 SDK, Spring AI)

## Verify

모두 HTTP 입구와 DB로 확인한다. LLM은 테스트용 `ActionSuggester`가 대신한다. 정한 답을 주거나, 기다리거나, 실패하고, 받은 입력을 기록한다. 되짚어 보기를 마친 세션은 review의 도우미(또는 `highlights` 행 직접 넣기)로 만든다. 시각은 테스트 시계로 움직인다. 아래 "표준 세션"은 `confirmed` 문장 4개(hl1~hl4)가 있고 되짚어 보기를 마친 세션이다.

- 제안 받기 (ACT-01·04·07)
  - V1 (ACT-01) 표준 세션, LLM이 제안 3개(S1·S2, S3, S4) → 200, `proposed` 3행 `slot` 1·2·3, 각 `sources`가 hl1·hl2 / hl3 / hl4, `regenerationsLeft: 3`, 상태 `generated`, `llm_calls_used: 1`
  - V2 (P-ACT-03) LLM이 2개만 → 200, 제안 2개(채우지 않음)
  - V3 (ACT-07) 같은 요청을 다시 → 200, 같은 `suggestionId`·`content`, LLM 호출 수 그대로
  - V4 (ACT-01) `confirmed` 0개, `dismissed`만 있는 마친 세션 → 409 `NO_HIGHLIGHTS`, LLM 안 부름 / 1개 → 200
  - V5 `reviewing`·열린 세션 → 409 `INVALID_STATE`, LLM 안 부름
  - V6 (P-ACT-01) 같은 사용자의 다른 마친 세션에 문장이 있어도 → LLM 입력에는 이 세션 문장만
  - V7 (P-ACT-01) LLM이 준 번호 밖 근거(`S9`), 근거 0개·4개, 201자 문구, 공백 문구를 섞어서 → 그 제안만 버리고 나머지는 200 / 모두 어긋나면 → 503 `ACTION_UNAVAILABLE`, 상태 `none`, 제안 행 0
  - V8 (ACT-04) LLM이 10초 넘게 기다림 → 503 `ACTION_UNAVAILABLE`, 상태 `none`, 제안 행 0, `highlights` 그대로 / 다음 요청에서 LLM이 답하면 → 200
  - V9 (ACT-04) LLM이 오류 → 503, 상태 `none`
  - V10 문장 35개 세션 → LLM 입력이 30개(순서대로 앞 30개)
  - V11 (ACT-01) 지운 문장(`deleted_at`) 하나가 있는 세션 → LLM 입력에 없음
- 동시성과 상한 (ADR 0014, R2·R3)
  - V12 (위험: 동시성) 같은 세션에 동시에 다섯 번 × 10회 → 200과 409 `SUGGESTION_IN_PROGRESS`만 나옴, LLM 호출 1번, `proposed` 행은 한 묶음, 200들은 같은 `suggestionId`
  - V13 (위험: 동시성) LLM이 기다리는 동안 다른 요청 → 409 `SUGGESTION_IN_PROGRESS` / LLM이 답한 뒤 → 200, 같은 제안
  - V14 (위험: 동시성, R3) `generating`(`attempt` 1)인 채로 31초 지남 → 다음 요청이 가져가 200, `attempt: 2` / 정확히 30초 → 가져감(`<=`) / 29초면 → 409 `SUGGESTION_IN_PROGRESS`
  - V15 (위험: 동시성, R3) 시도 1의 LLM이 늦게 답하고 그사이 시도 2가 저장을 마침 → 시도 1의 제안은 남지 않음, `proposed` 행은 시도 2 것뿐(최대 3), 시도 1 요청은 500이 아님(200 저장된 제안 또는 409)
  - V16 (위험: 자원소모, R2) LLM이 계속 실패, 6번 부른 뒤 일곱 번째 → 503, LLM 호출 수 6 그대로 / 다섯 번 실패 뒤 여섯 번째 성공 → 200
  - V17 (위험: 동시성) DB 안전망: `slot` 1의 `proposed`가 있는데 같은 `slot`에 `proposed`를 넣으면 → 유일 제약 위반 / 같은 `slot`이 `dismissed`면 → 들어감
- 다시 제안 (ACT-02, P-ACT-02)
  - V18 제안 3개 중 1개를 남기고 → 200, 남긴 것은 같은 ID·`slot`, 나머지 두 행 `replaced`, 새 `proposed` 2개는 빈 `slot`, `regenerationsLeft: 2`, LLM 입력에 남긴 문구
  - V19 LLM이 1개만 → `proposed` 2개(남긴 것 + 새 것)
  - V20 세 번 다시 제안한 뒤 네 번째 → 409 `REGENERATE_LIMIT`, LLM 안 부름 / 세 번째 → 200 `regenerationsLeft: 0`
  - V21 (D16) 다시 제안 중 LLM 실패 → 503, `regenerationsLeft` 그대로, 제안 행 그대로, 상태 `generated`
  - V22 `keepIds`에 다른 세션의 제안, `replaced`된 제안, 같은 ID 두 번, 제안 3개 모두 → 각 422 `VALIDATION_FAILED`, LLM 안 부름 / `[]` → 200, 모두 교체
  - V23 `none`(첫 제안 실패한) 세션·`finished` 세션 → 409 `INVALID_STATE`
  - V60 (위험: 자원소모, R2) `llm_calls_used = 6`인 `generated` 세션에 다시 제안 → 503 `ACTION_UNAVAILABLE`, LLM 안 부름, `regenerations_used`·제안 행 그대로 / `regenerations_used = 3`이고 `llm_calls_used = 6` → 409 `REGENERATE_LIMIT`
  - V24 (위험: 동시성) 다시 제안을 동시에 두 번 × 10회 → 하나는 200, 하나는 409 `SUGGESTION_IN_PROGRESS`, `regenerations_used` 1 늘어남, `proposed` 최대 3
- 저장과 넘기기 (ACT-02·03)
  - V25 (ACT-02) 3개 중 2개(`slot` 3·1) 고름 → 201, `actions` 2개 `slot` 1·3 순, `todo`, `saved_at` 있음, 나머지 1개 `dismissed`, 상태 `finished`
  - V26 (ACT-03) 고친 문구로 → `content`는 고친 문구, `original_content`는 LLM 문구 / 200자 → 201, 201자·공백만 → 422 `VALIDATION_FAILED`, 제안 그대로 `proposed`
  - V27 (ACT-02) `accept: []` → 201 `actions: []`, 모두 `dismissed`
  - V28 다른 세션의 제안 ID, `dismissed`·`replaced` ID, 같은 ID 두 번 → 422, 상태 `generated` 그대로
  - V29 (ADR 0010) 같은 키·같은 본문으로 다시 → 201 같은 본문, 행 그대로 / 같은 키, 다른 `accept` → 422 `IDEMPOTENCY_KEY_REUSED`
  - V30 (ADR 0010 7번) 마친 뒤 새 키로 → 201, 저장된 해보기로 같은 `actions`
  - V31 (위험: 중복) 같은 키로 동시에 다섯 번 × 10회 → 201 또는 409 `IDEMPOTENCY_IN_PROGRESS`, 201들은 같은 본문, `todo` 행은 한 번 몫
  - V32 `generating` 세션 → 409 `SUGGESTION_IN_PROGRESS` / 제안이 없는 `none` 세션 → 409 `INVALID_STATE`
  - V33 (위험: 동시성) finish와 다시 제안을 동시에 × 10회 → (finish 201, 다시 제안 409 `INVALID_STATE`) 또는 (다시 제안 200 뒤 finish 201, 또는 finish 409 `SUGGESTION_IN_PROGRESS`) 중 하나. 끝나면 `finished`인데 `proposed` 행이 남은 경우는 없다
  - V34 키 없음 → 422 `VALIDATION_FAILED`
  - V35 (ACT-07) 마친 뒤 제안 받기 → 200 `status: finished`, 각 제안의 `result`(`todo`·`dismissed`), LLM 안 부름 / 하나를 `done`으로 바꾼 뒤 → 그 제안 `result: done` / 하나를 지운 뒤 → 그 제안이 `suggestions`에서 빠지고 나머지는 그대로
- 완료 요약 (ACT-05·06)
  - V36 (ACT-05) 사진 4장, 문장 3개, 해보기 2개 저장, 1개는 지움 → `photoCount: 4`, `savedCount: 3`, `actions` 1개, `readSeconds`는 세션 값 / 남은 하나를 `done`으로 바꾼 뒤 → `actions`에 그대로 있고 `savedCount: 3` 그대로
  - V37 (ACT-06) 처음 문장을 남긴 세션, `notificationAsked: false` → `true` / 같은 사용자의 두 번째 문장 세션 → `false` / 처음 세션인데 `notificationAsked: true` → `false`
  - V38 (ACT-06) 사진 0장 세션, 문장 0개 세션 → `false`, `savedCount: 0` / 문장을 모두 지운 첫 세션 뒤의 다음 문장 세션 → `false`
  - V39 열린 세션 → 409 `INVALID_STATE` / 사진 없이 끝난 세션 → 200
- 목록과 상세 (MY-06·07)
  - V40 (MY-06) 해볼 것 3개(저장 시각 1·2·3), 해본 것 2개(완료 시각 2·1) → `todo` 3·2·1 순, `done` 순서 맞음, `counts {3, 2}` / `proposed`·`dismissed`·지운 것은 목록과 `counts`에 없음 / (위험: 권한) 다른 사용자의 `todo`·`done` 해보기가 있어도 → 내 목록·`counts`·책 상세 `actionCount`에 없음
  - V41 (MY-06) `limit=2` → 2개, `nextCursor`로 나머지 1개, 겹치거나 빠짐 없음 / `saved_at`이 같은 해보기 3개를 `limit=2`로 → `id` 내림차순, 2쪽에서 겹치거나 빠짐 없음(`done`의 `done_at`도 같음) / `limit=51` → 422 `VALIDATION_FAILED`
  - V42 `bookId=책A` → 책A 것만, `counts`도 책A만 / 남의 책 ID → 404 / `status=proposed` → 422
  - V43 (MY-07) 상세 → 문구, `savedAt`, `doneAt`, `sources`의 글·책 제목·쪽수 / 고친 문장(`edited_text`)이면 그 글
  - V44 `dismissed` 제안 ID·지운 해보기 상세 → 404
- 고치기와 완료 (MY-06·08)
  - V45 (MY-06) `done`으로 → `done_at = 지금`, 목록 `done`에 / `todo`로 → `done_at: null` / 이미 `done`인데 다시 `done` → `done_at` 그대로
  - V46 (MY-08) 문구 고침 → `content` 바뀜, `original_content` 그대로 / 공백만·201자·빈 본문·`status: dismissed`·`status: proposed` → 422 `VALIDATION_FAILED`, 행 그대로
  - V47 `proposed` 제안에 PATCH → 404, 상태 그대로 / `proposed`·`dismissed` 제안에 DELETE·restore → 404, 상태 그대로 / 지운 해보기에 PATCH → 404, 내용 그대로
- 삭제와 되살리기 (MY-09)
  - V48 지움 → 204, 목록·상세·`actionCount`에서 빠짐, 출처 `highlights` 행 그대로 / 다시 지움 → 204, `deleted_at` 그대로
  - V49 9분 59초 뒤 restore → 200, 목록 같은 자리(`saved_at` 그대로) / 정확히 10분 0초·10분 1초 뒤 → 410 `RESTORE_EXPIRED`, 여전히 빠짐 / 지우지 않은 것 restore → 200 그대로
- 다른 모듈 (ACT-07, LIB-04·05)
  - V50 (ACT-07) `generated` 세션 1개, `finished` 1개, 첫 제안 실패한 `none` 1개, `reviewing` 1개 → `pending`이 review 1줄 + action 1줄(`suggestionCount: 3`), `endedAt` 최근 순, `pendingTotal: 2` / `generated` 세션에서 다시 제안한 뒤 → `generated_at` 그대로, `pending` 순서 안 바뀜
  - V51 (ACT-07) action `pending` 21개 → 20줄, `pendingTotal: 21` / 다른 사용자의 세션 → 없음
  - V52 (LIB-04) 책A에 저장 2개(하나 `done`), `dismissed` 1개, 지운 것 1개 → `actionCount: 2` / 다른 책 → 0
  - V53 (LIB-05) 해보기가 있는 책 삭제 → 204, 그 책 세션의 `action_items`·`action_sources`·`action_suggestion_states` 행 없음 / 다른 책의 행 그대로
- 권한과 로그인
  - V54 (위험: 권한) 남의 세션에 제안·다시 제안·저장·요약 → 404, 남의 상태·행 그대로, LLM 안 부름 / 내 세션 → 200·201
  - V55 (위험: 권한) 남의 해보기에 상세·PATCH·DELETE·restore → 404, 남의 행 그대로 / 내 것 → 200·204
  - V56 열 개 API 모두 토큰 없음 → 401 `UNAUTHORIZED`
- 그 밖
  - V57 (위험: 데이터노출) LLM 입력에 문장 글만 있고 사용자 ID·이메일·책 제목이 없다. 제안 받기 중 남은 로그에 문장 글·제안 글이 없다
  - V58 API 키가 빈 설정으로 띄움 → 서버가 뜨고 제안 받기 → 503 `ACTION_UNAVAILABLE`
  - V59 모듈 경계: action → session·highlight·book·user·event, library → action 방향만. 거꾸로는 없다(ADR 0008 검사)

## Deferred

- 사용자별 LLM 요청 제한(`429`, `conventions.md` "요청 제한"): 공통 요청 제한을 만들 때
- 지운 해보기를 완전히 지우는 예약 작업(Q3)
- `action_*`·`llm_called` 이벤트, 저장률 집계(Q4): 이벤트 모듈
- 출처 문장을 지웠을 때 "지운 문장"으로 보이기: 문장 삭제(MY-05)를 만드는 highlights 폴더. 지금은 문장 삭제가 없다
- 계정을 지울 때 해보기 행 정리: 계정 완전 삭제 작업(CAP·review도 미룸)
- 제안을 워커가 미리 만들기: `open-questions.md`
- 실제 Anthropic API를 부르는 테스트: 인수 테스트는 가짜 `ActionSuggester`만 쓴다. 프롬프트 품질은 실제 문장으로 따로 본다
