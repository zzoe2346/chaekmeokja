# Spec: 독서 세션 시작·끝·자동 종료

intent: [intent.md](intent.md) · previous: 옛 기획 [`2026-10-30-session-capture`](../2026-10-30-session-capture/spec.md)의 SES-01~04·P-SES-01·02(CAP은 그 폴더에 남는다)
depends: none

이 폴더가 SES의 기준 문서다. 화면 동작(책 고르기 시트, S05에서 나가지 못함)은 옛 기획 그대로 앱 몫이다.

## Design

### 세션 한 개의 모양

```json
{ "id": "se_7h2m...", "bookId": "bk_8f3k...", "status": "open",
  "startedAt": "2026-11-05T00:00:00Z", "endedAt": null, "endedReason": null,
  "photoCount": 0, "readSeconds": null }
```

- `status`: `open`·`done`. `reviewing`은 CAP에서 생긴다(사진이 있을 때). 상태 그림은 [`conventions.md`](../../common/conventions.md) "상태 값" 그대로.
- `endedReason`: `user`·`auto`, 열려 있으면 `null`.
- `photoCount`: 이번에는 항상 0. CAP이 채운다.
- `readSeconds`: 열려 있으면 `null`(앱이 `startedAt`으로 타이머를 센다, SES-02). 끝나면 `endedAt - startedAt`(초, 내림).
- 옛 응답의 `lastActivityAt`은 넣지 않는다. 사진 업로드 기록용이라 CAP이 필요하면 더한다.

### 6시간 지난 세션 닫기 (SES-04, P-SES-02)

- 예약 작업은 두지 않는다. session 모듈의 모든 입구가 먼저 그 사용자의 만료 세션을 닫는다.
  - `UPDATE reading_sessions SET status='done', ended_at = started_at + 6h, ended_reason='auto' WHERE user_id = ? AND status='open' AND started_at <= now - 6h`
  - 조건부라 동시에 여러 번 돌아도 결과가 같다.
- 입구: `POST /sessions`, `GET /sessions/{id}`, `POST /sessions/{id}/end`, 공개 인터페이스 `Sessions`의 `openSession`·`recentEnded`, `BookDeleted` 리스너.
- 그래서 6시간이 지난 뒤 어느 API로 보든 그 세션은 `done`이다. 그 전까지 DB에 `open`으로 남는 것은 밖에서 보이지 않는다.
- 6시간은 `chaekmeokja.policies.session-auto-end-after`(기본 `6h`)에서 읽는다. 앱은 쓰지 않으므로 `/app-config`에 넣지 않는다.

### POST /sessions (SES-01)

`{ "bookId": "bk_..." }` → `201` + 세션 한 개.

- 한 트랜잭션: 만료 세션 닫기 → book 공개 인터페이스로 책 행을 잠그고(`FOR UPDATE`) `finished`면 `reading`으로, `last_read_at`을 시작 시각으로 → 세션 행 넣기.
- `bookId`가 없거나 형식이 틀리면 `422 VALIDATION_FAILED`. 없는 책·남의 책은 `404 NOT_FOUND`.
- 열린 세션이 있으면 `409 SESSION_ALREADY_OPEN` + `details: { "sessionId", "bookId" }`(P-SES-01). 책 상태와 `last_read_at`은 그대로.

### GET /sessions/{sessionId} (SES-02)

`200` + 세션 한 개. 남의 세션·없는 세션은 `404 NOT_FOUND`.

### POST /sessions/{sessionId}/end (SES-03)

`{ "endedAt": "..." }`(선택) → `200` + 세션 한 개.

- `endedAt`은 앱이 "독서 끝"을 누른 시각. 없으면 서버 시각.
- 서버는 `startedAt` ≤ 값 ≤ min(서버 현재, `startedAt + 6h`)으로 잘라 맞춘다. 거절하지 않는다. 형식이 틀리면 `422 VALIDATION_FAILED`.
- 사진이 없으니 `done`, `endedReason: user`.
- 이미 끝난 세션(사용자가 끝냈든 자동이든)이면 아무것도 바꾸지 않고 지금 값을 준다(멱등).

### GET /library의 openSession (SES-01)

- `{ id, bookId, startedAt, photoCount }`, 없으면 `null`. library가 `Sessions.openSession(userId)`로 읽는다.
- 6시간이 지난 세션은 이때 닫혀 `null`이 된다.

### GET /books/{bookId}의 sessions (LIB-04)

```json
"sessions": [ { "id": "se_...", "startedAt": "...", "endedAt": "...", "readSeconds": 3600, "highlightCount": 0 } ],
"sessionTotal": 1
```

- 끝난 세션만, `started_at` 내림차순으로 최대 20개(`book-detail-sessions-limit`). `sessionTotal`은 끝난 세션 전체 수. 열린 세션은 `/library`의 `openSession`으로 보인다.
- `highlightCount`는 highlights가 채운다. 날짜는 앱이 `startedAt`을 사용자 시간대로 바꿔 보인다.
- **이 API의 응답을 만드는 코드를 book에서 library로 옮긴다.** URL과 나머지 응답은 그대로다. book은 책 한 권을, session은 세션 목록을 공개 인터페이스로 주고 library가 모은다.

### 책 지우기 (LIB-05)

- book은 이미 책 행을 잠근 뒤 `BookDeleted`를 낸다. session이 이 이벤트를 `@EventListener`로 받아 같은 트랜잭션에서:
  1. 만료 세션을 닫는다.
  2. 그 책에 열린 세션이 있으면 `409 BOOK_HAS_OPEN_SESSION`을 던진다. 트랜잭션이 되돌아가 책은 남는다.
  3. 없으면 그 책의 세션을 모두 지운다.
- 시작과 삭제가 같은 책 행 잠금을 잡으므로 동시에 와도 하나가 먼저 끝난다. 시작이 이기면 삭제는 409, 삭제가 이기면 시작은 404.

### 데이터

새 마이그레이션 `V7__reading_sessions.sql`.

| 칸 | 뜻 |
| --- | --- |
| `id` | 내부 ID |
| `public_id` | `se_`, 유일 |
| `user_id` | FK `users`. 열린 세션 하나 규칙과 "누구의 것" 조건에 쓴다 |
| `book_id` | FK `books` |
| `status` | `open`·`done` (`reviewing`은 CAP) |
| `started_at`, `ended_at`(null 가능), `ended_reason`(null 가능) | |
| `created_at`, `updated_at` | |

- 부분 유일 인덱스 `(user_id) WHERE status = 'open'`.
- 책 상세 인덱스 `(book_id, started_at desc) WHERE status <> 'open'`.
- `last_activity_at`, `review_completed_at`, `regenerations_used`, `suggestion_status`는 그 칸을 쓰는 기능(CAP, review, action)이 더한다.

### 정책 (옛 기획에서 옮김)

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-SES-01 | 동시에 열 수 있는 세션 | 사용자당 1개 | 한 번에 한 권을 읽는다는 가정. 독서 중엔 서재로 나갈 수 없어 화면에서는 생기지 않고, 기기 두 대 같은 예외를 서버가 409로 막는다 |
| P-SES-02 | 세션 자동 종료 | 시작 후 6시간 (2026-10-30 확정) | 폰이 잠겨 있어 활동을 알 수 없으니 최대 기한 하나로 둔다. 잊은 세션의 읽은 시간은 6시간에서 끊긴다 |

### 모듈

- `session`(새 모듈): `reading_sessions` 표, `/sessions` API, 공개 인터페이스 `Sessions`(`openSession`, `recentEnded`, `endedCount`), `BookDeleted` 리스너.
- `book`: `Books`에 `startReading(userId, bookPublicId, at)`를 더한다(잠금, `reading`으로, `last_read_at`). 책 한 권을 공개 인터페이스로 준다. `GET /books/{id}` 컨트롤러는 library로 옮긴다.
- `library`: `GET /books/{bookId}`를 맡는다. `/library`의 `openSession`을 채운다.
- 의존: library → session → book, library → book. 거꾸로는 없다(ADR 0008 검사).

### 같이 고칠 문서

- `common/data-model.md`: `READING_SESSIONS`에 `public_id`, `user_id`, 인덱스. 다른 칸은 그 기능이 더한다고 적는다.
- `common/screens.md`: S03 책 고르기 시트와 S05의 기준을 이 폴더로.
- `server/CLAUDE.md` 패키지 구조: `session/` 줄, `library/`에 책 상세.
- `work/README.md`: 옛 형식 표의 session-capture 줄에 "SES는 `2026-11-05-session-reading`으로 옮김". 옛 폴더는 CAP이 옮겨질 때 지운다.
- `dev/roadmap.md` 4번: SES 상태.

### 이미 나간 앱

- 나간 앱이 없다. 책 상세에 `sessionTotal`을 더하는 것은 칸 추가라 깨지지 않는다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | SES-01~04와 library가 넘긴 여섯 가지 | 넘긴 일은 모두 세션 표가 있어야 해서 미루면 갈 곳이 없다 |
| 이벤트, 계정 정리 예약 작업 | 다음 일로 | 이벤트 표가 없다. 계정 정리는 사진 파일 정리와 함께 CAP에서 |
| [위험: 동시성] 열린 세션 하나 | `user_id` + 부분 유일 인덱스, 진 쪽은 409 | 사용자 행 잠금은 user 표를 넘본다. 확인한 뒤 넣기는 동시에 둘이 생긴다 |
| [위험: 시간] 자동 종료 기록 | 입구마다 조건부 UPDATE로 먼저 닫기 | 예약 작업은 돌기 전 틈을 결국 같은 방식으로 메워야 하고, 여러 서버와 켜고 끄기 틀이 필요하다. 저장 없이 계산만 하면 뒤 모듈이 `status`로 조회할 때마다 계산을 잊지 않아야 한다 |
| [위험: 시간] 끝낸 시각 | 앱 시각을 받아 `[startedAt, min(now, startedAt+6h)]`로 자름 | 서버 시각만 쓰면 오프라인 재시도가 늦게 닿은 만큼 읽은 시간이 는다. 범위 밖을 422로 거절하면 기기 시계가 조금 틀린 사용자가 끝내지 못한다 |
| 열린 세션의 `readSeconds` | `null`, 앱이 센다 | 서버가 매번 계산해 주면 응답마다 값이 달라져 캐시와 비교가 어렵다 |
| [위험: 자원소모] 책 상세 세션 | 끝난 세션 최근 20개 + `sessionTotal` | 전부 주면 응답이 끝없이 커진다. 서재의 읽는 책과 같은 방식 |
| [위험: 동시성] 시작과 책 삭제 | 둘 다 책 행 `FOR UPDATE` | 외래키에만 맡기면 사용자에게 500이 간다 |
| [위험: 변경] 책 상세 소유 | library로 옮김 | book이 session을 부르면 순환한다. 따로 부르면 앱이 두 번 부르고 해보기·문장 때 또 생긴다. 의존 뒤집기는 누가 채우는지 안 보인다(`/library` 때와 같은 판단) |

## Verify

모두 HTTP 입구에서 확인한다. 시각은 테스트 시계(`Clock`)로 움직인다.

- `POST /sessions` (SES-01)
  - V1 읽는 책으로 시작 → 201, 응답 모양, `status: open`, `photoCount: 0`, `readSeconds: null`. 책의 `lastReadAt`이 시작 시각, 서재 맨 위로 온다
  - V2 다 읽은 책으로 시작 → 201, 책이 `reading`. 읽는 책으로 시작하면 상태 그대로
  - V3 열린 세션이 있는데 다른 책으로 시작 → 409 `SESSION_ALREADY_OPEN`, `details.sessionId`·`bookId`가 열린 세션의 것, 새 책의 상태와 `lastReadAt`은 그대로 / 열린 세션을 끝낸 뒤 시작 → 201
  - V4 같은 사용자가 동시에 다섯 번 시작 × 10회 → 201은 한 번, 나머지 409, 열린 세션 1개 / 다른 두 사용자가 동시에 시작 → 둘 다 201
  - V5 `bookId` 없음·빈 값 → 422 `VALIDATION_FAILED`. 없는 책 → 404
- `GET /sessions/{id}` (SES-02)
  - V6 열린 세션 → 200, `status: open`, `photoCount: 0`, `readSeconds: null`
- `POST /sessions/{id}/end` (SES-03)
  - V7 시작 + 40분에 `endedAt` 없이 끝 → 200, `done`, `endedReason: user`, `readSeconds: 2400`
  - V8 서버 시각은 시작 + 4시간, `endedAt`은 시작 + 1시간 → `readSeconds: 3600`
  - V9 `endedAt`이 시작보다 이전 → `readSeconds: 0` / 서버 현재보다 미래 → 서버 현재로 / 형식이 틀림 → 422
  - V10 끝난 세션에 다시 끝(다른 `endedAt`) → 200, `endedAt`·`readSeconds` 처음 값 그대로
- 자동 종료 (SES-04, P-SES-02)
  - V11 시작 + 6시간 1초에 `GET /sessions/{id}` → `done`, `endedReason: auto`, `endedAt = startedAt + 6h`, `readSeconds: 21600` / 시작 + 5시간 59분 → `open`
  - V12 6시간 지난 열린 세션이 있을 때 새로 시작 → 201(먼저 닫힘), 옛 세션은 `auto`
  - V13 6시간 지난 세션에 끝 → 200, `endedReason: auto`, `readSeconds: 21600`(사용자가 끝낸 것으로 바뀌지 않음)
  - V14 6시간 지난 세션에 `GET /sessions/{id}` 다섯 개와 끝 하나를 동시에 → 모두 같은 `endedAt`, `endedReason: auto`
- `GET /library` (SES-01)
  - V15 열린 세션 있음 → `openSession`이 `{ id, bookId, startedAt, photoCount: 0 }` / 없음 → `null` / 6시간 지남 → `null`
- `GET /books/{id}` (LIB-04)
  - V16 끝난 세션 21개 + 열린 세션 1개 → `sessions` 20개(최근 순, 열린 세션 없음), `sessionTotal: 21`, 한 줄의 모양과 `highlightCount: 0`
  - V17 세션 없는 책 → `sessions: []`, `sessionTotal: 0`. 나머지 응답은 library로 옮기기 전과 같다(기존 LIB-04 테스트가 그대로 통과)
- 책 지우기 (LIB-05)
  - V18 열린 세션이 있는 책 삭제 → 409 `BOOK_HAS_OPEN_SESSION`, 책과 세션이 남음 / 끝난 세션만 있는 책 삭제 → 204, 그 세션들이 `GET /sessions/{id}`에서 404
  - V19 6시간 지난 열린 세션의 책 삭제 → 204(먼저 닫힘)
  - V20 같은 책에 시작과 삭제를 동시에 × 10회 → 매번 (201, 409) 또는 (404, 204) 중 하나, 세션이 지운 책을 가리키는 일 없음
- 권한
  - V21 남의 책으로 시작 → 404, 그 책의 상태·`lastReadAt` 그대로 / 내 책 → 201
  - V22 남의 세션 조회·끝 → 404, 그 세션은 `open` 그대로 / 없는 세션 ID → 404
- 로그인 필요
  - V23 세 API 모두 토큰 없음 → 401 `UNAUTHORIZED`
- 모듈 경계
  - V24 library → session → book 방향만 있고, book은 session·library를, session은 library를 모른다(ADR 0008 검사)

## Deferred

- 사진이 있으면 `reviewing`으로, `photoCount`, 늦게 온 사진, `lastActivityAt`: CAP
- 이벤트 `session_started`·`session_ended`: 이벤트 모듈을 만들 때. `ended_reason`은 행에 있다
- 지운 계정의 세션·책 정리 예약 작업: CAP에서 사진 파일 정리와 함께
- 책 상세 세션의 `highlightCount`: highlights
- 책 상세의 세션을 20개 넘게 보는 API: 화면이 필요해지면
- 열린 세션이 있는 책을 PATCH로 `finished`로 바꾸는 것: 지금은 막지 않는다. 앱에서는 S05를 나갈 수 없어 생기지 않는다
