# Spec: 서재와 책, 커서 페이지네이션

intent: [intent.md](intent.md) · previous: 옛 기획 [`2026-10-30-library`](https://github.com/zzoe2346/chaekmeokja/blob/88ea99ea0a730da4da247c9806ae6c38a6310d2b/docs/work/2026-10-30-library/spec.md)(이 폴더로 합치고 지웠다)

이 폴더가 LIB의 기준 문서다. 옛 기획에서 남길 것(화면 동작, 다른 기능이 채울 칸의 뜻, P-DATA-02)은 아래로 옮겼다. 결번: LIB-02. 계정 완전 삭제 방식은 [`2026-11-04-user-settings`](../2026-11-04-user-settings/spec.md)를 따른다.

## Design

### 책 한 권의 모양

```json
{ "id": "bk_8f3k...", "title": "[책 제목]", "author": "[저자]", "status": "reading",
  "highlightCount": 0, "lastReadAt": null, "createdAt": "2026-11-04T01:00:00Z" }
```

- `author`는 없으면 `null`(키는 있다). `status`는 `reading`·`finished`.
- `highlightCount`는 이번엔 항상 0, `lastReadAt`은 항상 `null`. highlights·session-capture가 채운다.

### GET /library (LIB-01)

```json
{
  "openSession": null, "pending": [], "pendingTotal": 0,
  "readingBooks": [ { "...": "책 한 권의 모양" } ], "readingBookTotal": 1,
  "finishedBookCount": 2,
  "todayReview": null, "recentHighlights": []
}
```

- `readingBooks`: `reading` 책을 `GET /books`와 같은 순서로 최대 20권(`library-reading-books-limit`). `readingBookTotal`은 `reading` 책 전체 수. 넘으면 앱이 `GET /books?status=reading`으로 모두 보여 준다.
- `openSession`·`pending`·`pendingTotal`·`todayReview`·`recentHighlights`는 이번엔 빈 값이다. 뜻은 아래 "다른 기능이 채울 칸"이고, 그 기능 때 채운다.

#### 다른 기능이 채울 칸 (옛 기획에서 옮김, 그 기능의 `/design`에서 다시 본다)

| 칸 | 뜻 | 채우는 기능 |
| --- | --- | --- |
| `openSession` | `{ id, bookId, startedAt, photoCount }`. 있으면 앱은 서재 대신 독서 중 화면(S05)으로 간다(SES-01). 없으면 `null` | session-capture |
| `pending` | "이어서 하기" 목록. 세션이 끝난 시각 최근 순, 최대 20개, 기한 없이 남는다(P-REV-07). `type: "review"`는 `reviewing` 세션 `{ sessionId, bookTitle, photoCount, remainingPhotoCount, endedAt }`이고 누르면 S08을 이어 간다(SES-04, REV-13). `remainingPhotoCount`는 임시 저장이 없는 사진 수(D06). `type: "action"`은 되짚어 보기를 마쳤지만 `proposed` 제안이 남은 세션 `{ sessionId, bookTitle, suggestionCount, endedAt }`이고, 누르면 LLM을 다시 부르지 않고 같은 제안으로 S10을 연다(ACT-07) | review, action |
| `pendingTotal` | `pending` 전체 수. 항상 준다 | review, action |
| `todayReview` | `{ reviewId, highlight: { id, text, bookTitle, page, savedAt } }`. 하루에 하나로 고정되고 푸시와 같은 문장이다(P-RVW-03). 남긴 문장이 없거나 그날 그 문장을 지웠으면 `null`(다른 문장으로 바꾸지 않는다). 알림 설정과 상관없이 준다(RVW-04) | reminder |
| `recentHighlights` | 최근 남긴 문장 `[{ id, text }]` | highlights |
| 책 상세 `sessions` | 세션마다 날짜, 읽은 분, 남긴 문장 수(LIB-04) | session-capture |
| 책 상세 `actionCount`, 책의 `highlightCount` | 이 책에서 나온 해보기 수, 남긴 문장 수 | action, highlights |

### POST /books (LIB-03)

`{ "title": "[책 제목]", "author": "[저자]" }` → `201` + 책 한 권.

- 제목·저자는 앞뒤 공백을 지운 값으로 검사하고 저장한다. 제목 1~100자 필수, 저자 0~100자(한글 한 글자를 1자로). 저자가 없거나 빈 문자열이면 `null`. 틀리면 `422 VALIDATION_FAILED`.
- 같은 책: 비교용 키(NFC 정규화 → 앞뒤 공백 제거 → 소문자, 저자 없음은 `''`)가 같은 책이 이미 있으면 `409 BOOK_DUPLICATE` + `details: { "bookId": "bk_..." }`. 가운데 공백은 그대로 비교한다.
- 같은 요청이 동시에 와도 책은 하나이고, 나머지는 `409 BOOK_DUPLICATE`.

### GET /books (LIB-01)

`?status=reading|finished&cursor=...&limit=20` → `{ "items": [책 한 권...], "nextCursor": "..." }`

- `status`는 선택. 없으면 둘 다. 다른 값이면 `422 VALIDATION_FAILED`.
- 순서: `last_read_at`이 있으면 그것, 없으면 `created_at` 내림차순, 같으면 `public_id` 내림차순.

### GET /books/{bookId} (LIB-04)

책 한 권의 모양 + `"sessions": []`, `"actionCount": 0`. 두 칸의 뜻은 "다른 기능이 채울 칸"이고 session-capture·action이 채운다. 문장·해보기 목록은 각각 `GET /highlights?bookId=`, `GET /actions?bookId=`.

### PATCH /books/{bookId} (LIB-05, LIB-06)

`{ "title", "author", "status" }` 중 보낸 칸만 바꾼다. → `200` + `GET /books/{bookId}`와 같은 본문.

- `title: null`은 `422`. `author`는 `null`이나 빈 문자열이면 지운다. 길이 규칙은 POST와 같다.
- `status`는 `reading`·`finished`만. 지금과 같은 값을 보내도 `200`.
- 바꾼 뒤 다른 책과 같아지면 `409 BOOK_DUPLICATE`이고 아무것도 바뀌지 않는다.
- 같은 책에 칸이 다른 PATCH가 동시에 와도 모두 반영된다.

### DELETE /books/{bookId} (LIB-05, P-DATA-02)

`204`. 그 뒤 그 책은 목록·상세·`/library`·중복 검사에 없고, 다시 지우면 `404`.

- 한 트랜잭션에서 book이 `BookDeleted(bookId)`를 Spring 동기 이벤트로 내고, 듣는 모듈이 같은 트랜잭션에서 자기 행을 지운 뒤 `books` 행을 지운다. `event_publication`은 쓰지 않는다.
- 지우는 것(그 표를 만드는 모듈이 리스너로 붙인다):

| 모듈 | 지우는 것 |
| --- | --- |
| session | 그 책의 세션 |
| photo | 사진(`replaced` 포함), 페이지 문장, 임시 저장, 처리 작업. 저장소 파일은 지울 목록으로 남기고 뒤에서 지운다 |
| highlight | 문장(소프트 삭제한 것 포함)과 임베딩 |
| action | 해보기(제안·소프트 삭제 포함)와 출처 연결 |
| reminder | 그 문장을 가리키는 복습 행. 그날의 `todayReview`는 `null`이 된다(옛 기획) |
| event | 지우지 않는다. 이벤트에는 ID와 숫자만 있다 |

- 이번에는 듣는 모듈이 없어 `books` 행만 지운다.
- 세션이 열린 책의 `409 BOOK_HAS_OPEN_SESSION`은 session-capture가 붙인다.

### 정책 (옛 `2026-10-30-settings`에서 옮김)

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-DATA-02 | 원본 사진 보관 | 계정이 있는 동안 보관. 사용자가 책을 지우면(LIB-05) 그 책의 사진도 함께 지운다 | 문장 상세에서 원본을 보여 주기 때문. 저장 비용은 session-capture 설계 때 다시 본다. 기간은 출시 전 확정(`open-questions.md`) |

### 화면 동작 (옛 기획에서 옮김, 앱 몫)

| ID | 화면 | 동작 |
| --- | --- | --- |
| LIB-01 | S03 | 책이 없으면 "첫 책을 추가해 보세요" 빈 상태와 책 추가 버튼. 복습할 문장이 없으면 복습 카드 자리를 숨긴다. "이어서 하기"는 최근 2개만 보이고 "N개 더 보기"로 펼친다(REV-13, ACT-07). 아래쪽에 "다 읽은 책 N"이 접혀 있고, 펼쳐서 누르면 책 상세(S15) |
| LIB-03 | S04 | 같은 책이면 "이미 서재에 있어요"로 알리고 `details.bookId`의 책으로 간다 |
| LIB-04 | S15 | 세션 목록(날짜·읽은 시간·문장 수), 이 책의 문장, 이 책에서 나온 해보기 |
| LIB-05 | S15 | 지우기 전에 확인을 거친다 |
| LIB-06 | S15 | 다 읽은 책에 "다시 읽는 중으로". 다 읽은 책으로 독서를 시작해도 저절로 돌아온다(SES-01, session-capture) |

### 계정 완전 삭제에서 book의 몫 (P-DATA-01)

- `users.deleted_at`이 찍힌 계정을 `UserAccounts`로 찾아, 그 계정의 책마다 위 DELETE와 같은 길로 지운다. 그래서 아래 데이터도 함께 지워진다.
- 예약 작업은 session-capture 때 사진 정리와 함께 만든다(settings Deferred와 같다).

### 페이지네이션 공통 도구 (common)

- 요청: `cursor`(선택), `limit`(선택, 기본 20). `limit`이 숫자가 아니거나 1~50 밖이면 `422 VALIDATION_FAILED`이고 맞추어 주지 않는다.
- 커서: `(정렬 값, public_id)`를 base64url로 감싼 불투명 문자열. 내부 bigint는 넣지 않는다. 풀 수 없으면 `400 BAD_REQUEST`.
- 응답: `{ "items": [...], "nextCursor": "..." }`, 마지막 페이지면 `nextCursor: null`. `limit + 1`개를 읽어 다음이 있는지 안다.
- 넘기는 도중 정렬 값이 바뀌면 겹치거나 빠질 수 있다. 받아들인다.

### 설정 (`application.yml`)

| 이름 | 값 | 앱에 | 근거 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.page-default-limit` | `20` | 아니오 | `conventions.md` 페이지네이션 |
| `chaekmeokja.policies.page-max-limit` | `50` | 아니오 | 같음 |
| `chaekmeokja.policies.library-reading-books-limit` | `20` | 아니오 | LIB-01 |
| `chaekmeokja.policies.book-title-max-length` | `100` | 예(`bookTitleMaxLength`) | LIB-03 |
| `chaekmeokja.policies.book-author-max-length` | `100` | 예(`bookAuthorMaxLength`) | LIB-03 |

### 데이터 (`V<다음 번호>__book.sql`, 새 표만)

- `books`: `id`, `public_id`(`bk_`, 유일), `user_id`(FK `users`), `title`, `author`(null 가능), `title_key`, `author_key`(`''` 가능), `status`, `last_read_at`(null 가능), `created_at`, `updated_at`.
- 유일 인덱스 `(user_id, title_key, author_key)`. 목록 인덱스 `(user_id, status, coalesce(last_read_at, created_at) desc, public_id desc)`.
- `last_read_at`은 이번엔 비어 있다. session-capture가 세션을 시작할 때 book의 공개 인터페이스로 고친다.
- settings가 `V3`·`V4`를 이미 썼고, 단위 4(계정 삭제)가 하나를 더 쓴다. 그 단위가 먼저 머지되고, book은 그다음 빈 번호를 쓴다.

### 모듈

- `book`: `books` 표, `/books` API, 공개 인터페이스 `Books`(library가 읽는 책·수를 읽고, 나중에 session이 책 확인과 `last_read_at` 고치기에 쓴다), `BookDeleted` 이벤트.
- `library`(새 모듈): `GET /library`만. 다른 모듈의 공개 인터페이스를 모아 응답을 만든다. 표가 없다. 이번에는 `book`만 부른다.
- `common`: 페이지네이션 도구.

### 같이 고칠 문서

- `common/conventions.md`: 페이지네이션 줄에 잘못된 `cursor`(400)와 `limit`(422) 처리, `/app-config` 예시에 두 칸(`bookTitleMaxLength`, `bookAuthorMaxLength`). `/app-config`는 settings 세션이 같은 줄을 고치므로 settings 머지 뒤에.
- `common/data-model.md`: `BOOKS` 칸, book 마이그레이션 설명. settings 단위 4도 이 파일을 고치므로 그 머지 뒤에 맞춘다.
- `common/screens.md`: S03의 API에 `readingBookTotal`이 넘을 때 `GET /books?status=reading`, 시안 지도의 S03 동작 기준을 이 폴더로.
- `server/CLAUDE.md` 패키지 구조: `library/`(서재 홈 모으기) 줄을 더하고 `book/`은 "책"으로.
- `work/README.md`: 옛 형식 표에서 library·settings 줄을 지운다. 이 폴더가 머지되는 PR에서 `2026-10-30-library/`와 `2026-10-30-settings/`를 지운다(settings의 SET-01~05는 `2026-11-04-user-settings`, SET-06은 그 plan의 App-only, P-DATA-02는 위 정책 표).

### 이미 나간 앱

- 나간 앱이 없다. 이번 응답에 비어 있는 칸은 나중에 채우기만 하고 모양은 그대로다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | LIB-01·03~06과 페이지네이션. 다른 기능 값은 키만 두고 비움 | 키를 나중에 더하면 그때마다 앱 계약을 다시 맞춰야 한다 |
| [위험: 부분실패·데이터노출] 책 삭제 | 한 트랜잭션 + 같은 트랜잭션의 동기 이벤트로 각 모듈이 바로 지움. 사진 파일만 뒤에서 | 소프트 삭제(`deleted_at`)는 사용자가 계속 앱을 써서 모든 조회가 거르기를 잊지 않아야 한다. book이 아래 모듈을 직접 부르면 의존이 거꾸로 된다 |
| 책 삭제와 계정 삭제의 차이 | 계정은 settings대로 `deleted_at` + 나중 정리, 책은 바로 지움 | 계정은 로그인이 막혀 거를 일이 없다 |
| 계정 정리 예약 작업 | 규칙만, 작업은 session-capture | 지금 지울 것은 `books`뿐. 여러 서버에서 두 번 도는 문제를 사진 정리와 한 번에 푼다 |
| [위험: 자원소모] 서재의 읽는 책 | 최대 20권 + `readingBookTotal` | 상한이 없으면 응답이 끝없이 커지고, 말없이 자르면 책이 사라져 보인다 |
| [위험: 변경] `/library` 소유 | 모으기만 하는 `library` 모듈 | book이 가지면 session과 순환한다(ADR 0008 검사). 의존을 뒤집으면 흐름이 안 보이고, 앱이 여러 번 부르면 "열 때 한 번"이 깨진다 |
| [위험: 동시성] 같은 책 | 비교용 키 + 유일 인덱스 | 사용자 행 잠금은 user 모듈의 표를 넘본다. 확인 뒤 넣기는 동시에 두 권이 생긴다 |
| [위험: 동시성] 동시 PATCH | 책 행 `SELECT … FOR UPDATE` 뒤 수정 | settings와 같은 이유. `@Version`은 진 쪽이 실패해 "모두 반영"과 맞지 않는다 |
| 정렬 키 | `last_read_at`, 세션 시작 때 고침. 없으면 `created_at` | 끝낼 때 고치면 지금 읽는 책이 맨 위에 오지 않는다. 세션에서 매번 계산하면 커서가 어렵다 |
| [위험: 자원소모] `limit` 밖 값 | 422, 맞추지 않음 | 조용히 맞추면 앱 버그가 숨는다 |
| 잘못된 커서 | 400 `BAD_REQUEST` | 앱이 받은 값을 그대로 돌려줄 뿐이라 틀리면 앱 버그다 |
| 저자 상한 | 100자 | 옛 기획에 없었다. 제목과 맞춘다 |
| 저자 지우기 | `null`·빈 문자열이면 지움 | 선택 칸이라 지울 수 있어야 한다. 제목 `null`은 422 |
| 같은 상태 다시 보내기 | 200 | 두 번 누르기나 재시도가 에러가 되지 않는다 |
| PATCH 응답 | 200 + 상세 본문 | settings와 같다 |

## Verify

모두 HTTP 입구에서 확인한다.

- `POST /books` (LIB-03)
  - 201, 응답 모양, `GET /books/{id}`와 같다. 저자 없음·빈 문자열·공백만 → `author: null`
  - 길이: 제목 100자 통과, 101자·빈 값·공백만 422. 저자 100자 통과, 101자 422. 한글 100자 통과
  - 중복: `" 책 "`·`"책"`, `"Book"`·`"book"`, 저자 없음과 빈 문자열은 같은 책 → 409와 기존 `bookId`. 저자만 다르면 다른 책. 다른 사용자의 같은 책은 상관없다
  - 동시: 같은 책 POST 다섯 개를 동시에 × 10회, 201은 한 번, 책은 하나
- `GET /books` (LIB-01, 페이지네이션)
  - 책 45권을 `limit=20`으로 넘기면 20·20·5, 마지막 `nextCursor: null`, 겹침·빠짐 없음, 순서는 `created_at` 내림차순
  - `status=finished`만, 없으면 둘 다, `status=done` 422
  - `limit` 0·51·`abc` 422, 50 통과. 깨진 커서 400
  - 남의 책은 목록에 없다
- `GET /library` (LIB-01)
  - 책 없음: `readingBooks: []`, `readingBookTotal: 0`, `finishedBookCount: 0`, 다른 칸은 `null`·`[]`·`0`이고 키는 모두 있다
  - 읽는 책 21권: 20권, `readingBookTotal: 21`. 다 읽은 책은 `readingBooks`에 없고 `finishedBookCount`에 센다
- `GET /books/{id}` (LIB-04): `sessions: []`, `highlightCount: 0`, `actionCount: 0`
- `PATCH /books/{id}` (LIB-05, LIB-06)
  - 칸 하나씩, 나머지는 그대로. `finished` → `/library`에서 빠짐, `reading` → 돌아옴. 같은 값 다시 200
  - `title: null` 422, `author: null` → 지워짐, `status: "done"` 422
  - 다른 책과 같아지는 제목 409이고 그대로
  - 동시: 제목 PATCH와 상태 PATCH를 동시에 × 10회, 모두 반영
- `DELETE /books/{id}` (LIB-05): 204, 그 뒤 상세 404, 목록·`/library`에 없음, 같은 제목으로 다시 추가하면 201, 다시 지우면 404
- 권한: 다른 사용자의 책 ID로 GET·PATCH·DELETE 모두 404 `NOT_FOUND`이고 그 책은 그대로. 없는 ID도 404
- 로그인 필요: 다섯 API와 `/library` 모두 토큰 없음이면 401 `UNAUTHORIZED`
- `GET /app-config`: `bookTitleMaxLength`, `bookAuthorMaxLength`가 설정과 같다
- 모듈 경계: `library`가 `book`의 공개 인터페이스만 쓰고, `book`은 `library`를 모른다(ADR 0008 검사)
- 로그와 이벤트: 책 제목·저자를 남기지 않는다(코드 리뷰)

## Deferred

- `/library`의 다른 칸, 책 상세의 `sessions`·`highlightCount`·`actionCount`: 그 기능 때
- `BOOK_HAS_OPEN_SESSION`, 다 읽은 책으로 독서를 시작하면 `reading`으로 돌아오기(SES-01), `last_read_at` 고치기: session-capture
- 책 삭제 리스너와 사진 파일을 지울 목록·작업: 각 표를 만드는 모듈. 아직 처리 중인 사진이 있는 책을 지울 때 워커의 늦은 결과를 어떻게 막을지는 session-capture에서(ADR 0011·0012와 함께)
- 지운 계정의 책 정리 예약 작업: session-capture
- "다 읽은 책" 목록을 다 읽은 날짜순으로 할지: 지금은 읽는 책과 같은 순서. 바꾸고 싶으면 `finished_at` 칸과 함께
- 화면: 읽는 책이 20권을 넘을 때의 "모두 보기"는 디자인 순서(`design/README.md` "바꿀 때")를 따라 iOS 때 그린다
