# library 인수 테스트 검토표

기능 문서: docs/product/features/library.md · API: docs/dev/api/library.md (페이지네이션은 docs/dev/api/conventions.md, P-DATA-02는 docs/product/features/settings.md)

공통 준비: 로그인한 사용자는 `support/AcceptanceTest.signUp`(auth 지원 코드)으로 만들고, 테스트마다 새 사용자를 쓴다. 책은 `support/Books`(이번에 더함)로 `POST /books`를 불러 만든다. 서버 시계는 저절로 흐르지 않아서, 순서를 보는 테스트는 책·세션 사이에 시계를 움직인다.

**"표시" 칸의 pending 떼는 때**: 표시가 없는 줄은 library 구현 때 pending을 뗀다. "session-capture"라고 적힌 줄은 독서 세션·사진 등록 API(`support/Sessions`로 부른다)가 있어야 해서 **session-capture 구현 때** pending을 뗀다. 남긴 문장·해보기가 있어야 보이는 값은 여기서 테스트하지 않고 해석 9에 어느 기능 몫인지 적었다.

## 대조표

| ID | 완료 기준(요약) | 테스트 | 확인하는 것(준비 → 요청 → 기대) | 경계값 | 표시 |
| --- | --- | --- | --- | --- | --- |
| LIB-01 | 빈 서재 모양 | Lib01LibraryTest | 새 사용자 → `GET /library` → 200, `openSession`·`todayReview` 키가 있고 null, `pending`·`readingBooks`·`recentHighlights`는 빈 배열, `pendingTotal`·`finishedBookCount`는 숫자 0 | | |
| LIB-01 | 읽고 있는 책 | Lib01LibraryTest | 책 A(저자 있음), 30초 뒤 책 B(저자 없음) 추가 → `readingBooks`가 [B, A], A의 제목·저자, `highlightCount` 숫자 0, `lastReadAt` 키가 있고 null, B의 `author` 키가 있고 null | | 해석 1·4 |
| LIB-01 | 다 읽은 책 N | Lib01LibraryTest | 3권 중 2권을 `status: finished`로 → `readingBooks`는 남은 1권, `finishedBookCount` 2 | | |
| LIB-01 | 남의 책은 안 보인다 | Lib01LibraryTest | A가 책 2권(1권 다 읽음) → B의 서재 `readingBooks` 비고 `finishedBookCount` 0, B의 `GET /books`는 `items` 비고 `nextCursor` null | | |
| LIB-01 | 로그인이 필요하다 | Lib01LibraryTest | 토큰 없이, 발급하지 않은 토큰으로 `GET /library`, `GET /books` → 모두 401 `UNAUTHORIZED` | | |
| LIB-01 | 책 목록 상태 거르기 | Lib01LibraryTest | 읽는 책 A·B(차례로), 다 읽은 책 C → `?status=reading`은 [B, A], `?status=finished`는 [C](`status` "finished"), status 없이는 A·B·C(순서 무관) | | 해석 4·7 |
| LIB-01 | 책 목록 상태 값 검증 | Lib01LibraryTest | `?status=done` → 422 `VALIDATION_FAILED` | | 해석 7 |
| LIB-01 | 커서 페이지 기본 20 | Lib01LibraryTest | 21권(10초 간격) → limit 없이 → 20권(최근 추가 20권, 최근 순)과 문자열 `nextCursor` → 그 커서로 → 가장 먼저 추가한 1권, `nextCursor` null | 20 / 21 | 해석 6 |
| LIB-01 | 딱 한 페이지 | Lib01LibraryTest | 20권 → limit 없이 → 20권 전부(최근 순), `nextCursor` null | 딱 20 | 해석 6 |
| LIB-01 | 커서 페이지 최대 50 | Lib01LibraryTest | 51권 → `limit=50` → 50권과 `nextCursor` → 그 커서로 → 가장 먼저 추가한 1권, `nextCursor` null | 50 / 51 | 해석 6 |
| LIB-01 | limit 1 | Lib01LibraryTest | 2권 → `limit=1` → 최근 추가한 1권과 `nextCursor` → 그 커서로 → 먼저 추가한 1권, `nextCursor` null | 딱 1 | 해석 6 |
| LIB-01 | limit 범위 | Lib01LibraryTest | `limit` 51, 0, -1, "many" → 각각 422 `VALIDATION_FAILED` | 51 거절 / 0 거절 | 해석 6 |
| LIB-01 | 모르는 커서 | Lib01LibraryTest | `cursor=not-a-cursor` → 400 `BAD_REQUEST` | | 해석 6 |
| LIB-01 | 페이지가 빠짐·겹침 없이 | Lib01LibraryTest | 12권 → `limit=5` 첫 페이지 → 새 책 1권 추가 → 커서를 따라 끝까지(각 페이지 5권 이하) → 모은 ID가 처음 12권과 정확히 같고 최근 추가 순(새 책은 끼지 않는다) | | 해석 6 |
| LIB-01 | 진행 중 세션 | Lib01LibraryTest | 책 추가 → 독서 시작 → `openSession`의 `id`·`bookId`·`startedAt`(시작 시각)·`photoCount` 0 → 20분 뒤 끝냄 → `openSession` null | | session-capture |
| LIB-01 | 이어서 하기(되짚어 보기) | Lib01LibraryTest | 시작 → 사진 2장 등록(파일은 안 올림) → 30분 뒤 끝냄 → `pending` 1개: `type` "review", `sessionId`, `bookTitle`, `photoCount` 2, `remainingPhotoCount` 2, `endedAt`(끝낸 시각), `pendingTotal` 1, `openSession` null | | session-capture, 해석 10 |
| LIB-01 | 이어서 하기 최대 20개 | Lib01LibraryTest | 사진 1장씩 찍고 끝낸 세션 20개(1분 간격) → `pending` 20개가 끝난 최근 순, `pendingTotal` 20 → 하나 더 → `pending`은 최근 20개(가장 먼저 끝난 것이 빠짐), `pendingTotal` 21 | 20 / 21 | session-capture, 해석 10 |
| LIB-01 | 이어서 하기는 기한 없이 남는다(P-REV-07) | Lib01LibraryTest | 사진 1장 찍고 끝낸 세션 → 시계를 30일 뒤로(다시 로그인) → `pending`에 그 세션 그대로, `pendingTotal` 1 | 30일 | session-capture, 해석 10 |
| LIB-01 | 마지막으로 읽은 책이 위로 | Lib01LibraryTest | 책 A, 30초 뒤 책 B → A로 25분 읽고 끝냄 → `readingBooks`와 `GET /books?status=reading`이 [A, B], A의 `lastReadAt`은 끝낸 시각, B는 null | | session-capture, 해석 4 |
| LIB-03 | 제목·저자로 추가 | Lib03AddBookTest | `POST /books` → 201, `id`가 `bk_`로 시작, 제목·저자, `status` "reading" → `GET /books/{id}`도 같은 제목·저자 | | 해석 1 |
| LIB-03 | 저자는 선택 | Lib03AddBookTest | 제목만 → 201, `author` 키가 있고 null | | 해석 1 |
| LIB-03 | 제목 1자 | Lib03AddBookTest | 제목 "책" → 201, 그 제목 | 딱 1 | 해석 2 |
| LIB-03 | 제목 100자 | Lib03AddBookTest | 한글 100자 제목 → 201, 그 제목 | 딱 100 | 해석 2 |
| LIB-03 | 제목 검증 | Lib03AddBookTest | 101자, "", "   ", 제목 칸 없음 → 각각 422 `VALIDATION_FAILED` → 책 목록이 비어 있다 | 101 거절 | 해석 2 |
| LIB-03 | 같은 책 | Lib03AddBookTest | 같은 제목·저자로 다시 → 409 `BOOK_DUPLICATE`, `details.bookId`는 처음 책 → 책 목록 1권 | | |
| LIB-03 | 공백·대소문자 무시 | Lib03AddBookTest | "Atomic Habits"/"James Clear" → "  atomic HABITS "/"JAMES clear  " → 409 `BOOK_DUPLICATE`, `details.bookId`는 처음 책 | | |
| LIB-03 | 저자 없는 같은 책 | Lib03AddBookTest | 저자 없이 추가 → 저자 칸 없이, 저자 "" 으로 다시 → 둘 다 409 `BOOK_DUPLICATE`, `details.bookId`는 처음 책 | | 해석 3 |
| LIB-03 | 저자가 다르면 다른 책 | Lib03AddBookTest | "데미안"/"헤르만 헤세" → "데미안"/"다른 저자", "데미안"/저자 없음 → 둘 다 201, 서로 다른 새 ID | | 해석 3 |
| LIB-03 | 다 읽은 책도 중복 | Lib03AddBookTest | 다 읽은 책과 같은 제목·저자 → 409 `BOOK_DUPLICATE`, `details.bookId`는 그 다 읽은 책 | | 해석 3 |
| LIB-03 | 중복은 내 서재 안에서 | Lib03AddBookTest | 다른 사용자가 가진 제목·저자 → 201, 다른 ID | | 해석 3 |
| LIB-03 | 동시에 같은 책 | Lib03AddBookTest | 같은 책 추가 5개 동시 → 201 하나, 나머지 4개 409 `BOOK_DUPLICATE`이고 `details.bookId`는 만들어진 책 → 책 목록 1권 | 5개 동시 | 해석 13 |
| LIB-03 | 로그인이 필요하다 | Lib03AddBookTest | 토큰 없이, 발급하지 않은 토큰으로 `POST /books` → 둘 다 401 `UNAUTHORIZED` | | |
| LIB-04 | 상세 | Lib04BookDetailTest | 책 추가 → `GET /books/{id}` → 200, `id`·제목·저자·`status` "reading", `sessions` 빈 배열, `highlightCount`·`actionCount` 숫자 0 | | |
| LIB-04 | 없는 책 | Lib04BookDetailTest | `bk_doesnotexist` → 404 `NOT_FOUND` | | |
| LIB-04 | 남의 책 | Lib04BookDetailTest | A의 책을 B가 상세 → 404 `NOT_FOUND` | | 해석 11 |
| LIB-04 | 로그인이 필요하다 | Lib04BookDetailTest | 토큰 없이, 발급하지 않은 토큰으로 상세 → 둘 다 401 `UNAUTHORIZED` | | |
| LIB-04 | 세션 목록 | Lib04BookDetailTest | 이 책 15분 읽기 → 다른 책 읽기 → 이 책 30분 읽기 → `sessions` 2개, 최근 순: 각 `id`, `startedAt`(시작 시각), `readSeconds` 1800·900, 최근 것의 `highlightCount` 0, 다른 책의 세션은 없다 | | session-capture, 해석 8 |
| LIB-05 | 다 읽음 | Lib05FinishOrDeleteBookTest | 책 2권 → 1권 `{status: finished}` → 200 → 상세 `status` "finished", `readingBooks`는 다른 1권, `finishedBookCount` 1, `?status=finished` 목록에 그 책 | | 해석 5 |
| LIB-05 | 삭제 | Lib05FinishOrDeleteBookTest | 책 → `DELETE` → 204 → 상세 404 `NOT_FOUND`, 책 목록·`readingBooks` 비어 있음 → 같은 제목·저자로 추가 → 201 다른 ID | | 해석 3 |
| LIB-05 | 다 읽은 책 삭제 | Lib05FinishOrDeleteBookTest | 다 읽은 책 → `DELETE` → 204 → `finishedBookCount` 0 | | |
| LIB-05 | 지운 책 | Lib05FinishOrDeleteBookTest | 지운 책을 다시 `DELETE`, `{status: finished}` → 둘 다 404 `NOT_FOUND` | | |
| LIB-05 | 남의 책 | Lib05FinishOrDeleteBookTest | A의 책을 B가 `DELETE`, `{status: finished}` → 둘 다 404 `NOT_FOUND` → A의 상세 `status` "reading" | | 해석 11 |
| LIB-05 | 로그인이 필요하다 | Lib05FinishOrDeleteBookTest | 토큰 없이, 발급하지 않은 토큰으로 `DELETE` → 둘 다 401 `UNAUTHORIZED` | | |
| LIB-05 | 읽는 중인 책은 못 지운다 | Lib05FinishOrDeleteBookTest | 독서 시작 → `DELETE` → 409 `BOOK_HAS_OPEN_SESSION` → 상세 200 → 독서 끝 → `DELETE` → 204 | | session-capture |
| P-DATA-02 | 책을 지우면 그 책의 사진도 | Lib05FinishOrDeleteBookTest | 시작 → 사진 1장 등록 → 끝냄(되짚어 보기 남음) → 책 `DELETE` 204 → `GET /sessions/{id}` 404 `NOT_FOUND`, `PATCH /photos/{id}` 404 `NOT_FOUND`, 서재 `pending` 비고 `pendingTotal` 0 | | session-capture, 해석 12 |
| LIB-06 | 제목·저자 고치기 | Lib06EditBookTest | `{title, author}` → 200 → 상세에 새 제목·저자, `status` "reading" | | 해석 5 |
| LIB-06 | 보낸 칸만 | Lib06EditBookTest | `{author}`만 → 200 → 저자만 바뀌고 제목 그대로 | | |
| LIB-06 | 제목 1자 | Lib06EditBookTest | 제목을 "책"으로 → 200 → 그 제목 | 딱 1 | 해석 2 |
| LIB-06 | 제목 100자 | Lib06EditBookTest | 한글 100자로 → 200 → 그 제목 | 딱 100 | 해석 2 |
| LIB-06 | 제목 검증 | Lib06EditBookTest | 101자, "", "   ", null → 각각 422 `VALIDATION_FAILED` → 제목 그대로 | 101 거절 | 해석 2 |
| LIB-06 | 다른 책과 같아지면 | Lib06EditBookTest | 책 X "Atomic Habits"/"James Clear", 책 Y → Y를 " atomic habits"/"JAMES CLEAR " → 409 `BOOK_DUPLICATE`, `details.bookId`는 X → Y 그대로 | | |
| LIB-06 | 저자만 고쳐 같아지면 | Lib06EditBookTest | "데미안"/"헤르만 헤세", "데미안"/"헤세" → 뒤의 것을 `{author: "헤르만 헤세"}` → 409 `BOOK_DUPLICATE`, `details.bookId`는 앞의 책 | | |
| LIB-06 | 자기 자신은 중복이 아니다 | Lib06EditBookTest | "atomic habits"/"james clear" → "Atomic Habits"/"James Clear"로 → 200 → 새 표기로 저장 | | 해석 3 |
| LIB-06 | 다시 읽는 중으로 | Lib06EditBookTest | 다 읽음 → `{status: reading}` → 200 → 상세 "reading", `readingBooks`에 그 책, `finishedBookCount` 0 | | |
| LIB-06 | 상태 값 검증 | Lib06EditBookTest | `{status: "done"}` → 422 `VALIDATION_FAILED` → `status` "reading" 그대로 | | 해석 7 |
| LIB-06 | 동시에 같은 이름으로 | Lib06EditBookTest | 책 두 권을 같은 제목·저자로 고치는 PATCH 2개 동시 → 200 하나, 409 `BOOK_DUPLICATE` 하나 → 그 제목인 책은 한 권 | 2개 동시 | 해석 13 |
| LIB-06 | 남의 책 | Lib06EditBookTest | A의 책을 B가 PATCH → 404 `NOT_FOUND` → A의 제목 그대로 | | 해석 11 |
| LIB-06 | 로그인이 필요하다 | Lib06EditBookTest | 토큰 없이, 발급하지 않은 토큰으로 PATCH → 둘 다 401 `UNAUTHORIZED` | | |
| LIB-06 | 다 읽은 책으로 독서 시작 | Lib06EditBookTest | 다 읽음 → 그 책으로 독서 시작 → 상세 "reading", `readingBooks`에 그 책, `finishedBookCount` 0 | | session-capture |

## 해석

### 해석 1 (LIB-01·03 책 응답 모양)
- 문서: `POST /books` → "`201` + 책". 책 하나의 모양은 `readingBooks` 예시(`id`, `title`, `author`, `highlightCount`, `lastReadAt`)뿐이고 `status`는 PATCH에만 나온다
- 이렇게 옮김: 책 응답(추가, 상세, 목록 `items`)에 `id`(`bk_`…), `title`, `author`, `status`("reading"·"finished")가 있다. 새 책은 "reading". 저자가 없으면 `author` 키가 있고 값은 null(키를 빼지 않는다). `readingBooks` 항목에는 `id`·`title`·`author`·`highlightCount`·`lastReadAt`만 본다
- 다른 해석: 저자가 없으면 `author` 키를 뺀다. 또는 `readingBooks`와 `GET /books` 항목이 다른 모양(예: 목록에는 `status`가 없음)
- 사람의 답: (머지 전에 채운다)

### 해석 2 (LIB-03·06 제목 검증)
- 문서: "제목은 1~100자 필수, 저자는 선택"
- 이렇게 옮김: 글자 수는 한글 한 글자를 1자로 센다. 빈 문자열, 공백뿐인 제목, 제목 칸 없음, PATCH의 `title: null`은 모두 422 `VALIDATION_FAILED`. 저장하는 제목의 앞뒤 공백을 지우는지는 확인하지 않는다
- 422에서는 `code`만 보고 `details.fields`(어느 칸인지)는 보지 않았다. `details.fields`의 모양이 conventions.md에 없어서다(auth·settings도 같다)
- PATCH의 `author: null`(저자 지우기)과 `author: ""`는 테스트하지 않았다. 저자를 지우는 것으로 볼지(session-capture의 `PATCH /photos`는 "null이면 지움") 정해 주면 테스트를 더한다
- 다른 해석: 길이를 앞뒤 공백을 뺀 뒤 센다(그러면 "   "는 0자로 422, 결과는 같다). 바이트로 센다. 저자에도 길이 제한(예: 100자)을 둔다 — 문서에 없어 테스트하지 않았다
- 사람의 답: (머지 전에 채운다)

### 해석 3 (LIB-03·05·06 "같은 책"의 범위)
- 문서: "앞뒤 공백과 대소문자를 무시하고 제목·저자가 같은 책이 있으면 409"
- 이렇게 옮김:
  - 저자 칸 없음, 저자 null, 저자 ""는 모두 "저자 없음"으로 같다. 한쪽만 저자가 있으면 다른 책
  - 다 읽은 책도 "서재에 있는 책"이라 중복이다(`details.bookId`로 그 책으로 간다)
  - 중복은 내 책 안에서만 본다. 지운 책은 중복이 아니다(다시 추가하면 새 ID)
  - PATCH에서 자기 자신과는 비교하지 않는다(대소문자만 고치는 것은 200)
  - 가운데 공백("Atomic  Habits")이나 한글 자모 정규화(NFC/NFD)는 테스트하지 않았다
- 다른 해석: 다 읽은 책은 다시 추가할 수 있다(새 책). 저자가 없는 책은 제목만 같아도 저자 있는 책과 중복이다
- 사람의 답: (머지 전에 채운다)

### 해석 4 (LIB-01 책 순서와 lastReadAt)
- 문서: `GET /books`는 "마지막으로 읽은 순서". `readingBooks`의 순서는 없다(SES-01 책 고르기는 "읽는 중인 책은 최근 순"). `lastReadAt`의 뜻은 예시 값뿐이다
- 이렇게 옮김: `lastReadAt`은 그 책의 마지막 세션이 끝난 시각, 읽은 적 없으면 null. 순서는 `lastReadAt`이 최근인 순이고, 읽은 적 없는 책은 추가한 시각을 대신 쓴다(그래서 방금 추가한 책은 위에 온다). `readingBooks`도 같은 순서. `status` 없이 `GET /books`를 부르면 상태와 상관없이 모든 책
- 다른 해석: `lastReadAt`은 마지막 세션의 시작 시각. 읽은 적 없는 책은 맨 뒤(nulls last). `status`는 필수(없으면 422)이거나 없으면 reading만
- 진행 중인 세션이 있는 책의 `lastReadAt`(시작 시각을 쓰는지)은 테스트하지 않았다
- 사람의 답: (머지 전에 채운다)

### 해석 5 (LIB-05·06 PATCH 응답)
- 문서: PATCH 요청 모양만 있고 응답은 없다
- 이렇게 옮김: 성공은 200. 본문은 확인하지 않고 `GET /books/{id}`로 바뀐 값을 본다(settings 해석 2와 같은 처리)
- 다른 해석: 200 + 책(추가 응답과 같은 모양)으로 고정한다. 또는 204
- 같은 상태로 다시 보내기(다 읽은 책에 `finished`)는 테스트하지 않았다(200으로 볼지 409 `INVALID_STATE`로 볼지)
- 사람의 답: (머지 전에 채운다)

### 해석 6 (LIB-01 커서 페이지, 공통 도구)
- 문서: "`?cursor=...&limit=20`(최대 50). 마지막 페이지면 `nextCursor: null`"(conventions.md)
- 이렇게 옮김:
  - `limit`이 없으면 20. 1~50만 받고, 51·0·음수·숫자가 아닌 값은 422 `VALIDATION_FAILED`(50으로 줄여 주지 않는다)
  - 남은 것이 딱 `limit`개면 그 페이지가 마지막이라 `nextCursor` null(빈 다음 페이지를 주지 않는다)
  - 서버가 준 적 없는 커서는 400 `BAD_REQUEST`(형식이 틀린 요청)
  - 커서는 "이 책 다음부터"를 가리킨다(offset이 아니다). 넘기는 중에 새 책이 생겨도 이미 본 책이 다시 나오거나 빠지지 않는다
- 다른 해석: 51 이상은 50으로 줄인다(400·422 없음). limit 형식 오류는 400 `BAD_REQUEST`. 남은 것이 딱 `limit`개면 커서를 주고 다음 페이지가 빈 배열. 모르는 커서는 422 또는 첫 페이지
- 다른 사용자의 커서, 커서와 다른 `status`를 섞은 요청은 테스트하지 않았다. `readingBooks`(서재)는 페이지가 아니고 읽는 책을 모두 준다고 보고 개수 제한을 테스트하지 않았다
- 사람의 답: (머지 전에 채운다)

### 해석 7 (LIB-01·06 상태 값 검증)
- 문서: `status`는 `reading|finished`. 다른 값일 때의 코드는 없다
- 이렇게 옮김: 목록의 `?status=`와 PATCH의 `status`에 다른 값이 오면 422 `VALIDATION_FAILED`
- 다른 해석: 400 `BAD_REQUEST`. PATCH는 409 `INVALID_STATE`(상태 전이 오류로 본다)
- 사람의 답: (머지 전에 채운다)

### 해석 8 (LIB-04 세션 목록의 칸 이름)
- 문서: "`sessions`(날짜, 읽은 분, 남긴 개수)". 칸 이름과 순서는 없다
- 이렇게 옮김: 항목은 `id`, `startedAt`(날짜는 앱이 시간대로 바꿔 보여 준다), `readSeconds`(세션 API의 `readSeconds`와 같은 이름·단위, "분"은 앱이 바꾼다), `highlightCount`. 최근에 시작한 순
- 다른 해석: `date`("2026-11-02", 사용자 시간대), `readMinutes`, `savedCount` 같은 이름. 오래된 순
- 사람의 답: (머지 전에 채운다)

### 해석 9 (다른 기능이 채우는 값: 어느 기능 때 pending을 떼는지)
- 로드맵: "`GET /library`의 다른 기능 값(`openSession`, `pending`, `todayReview`, `recentHighlights`)은 그 기능 때 채우고, 해당 인수 테스트도 그때 pending을 뗀다"
- 이렇게 옮김: library 구현 때 떼는 것은 빈 상태 모양(키가 있고 null·빈 배열·0)과 책 값뿐이다
- 여기 쓰고 **session-capture 때 떼는 것**(대조표 "표시"에 session-capture): `openSession`, `pending`의 `type: "review"`와 20개 제한·`pendingTotal`, `lastReadAt`과 읽은 순서, 상세 `sessions`, 독서 중인 책 삭제 409, 책 삭제 때 세션·사진 삭제, 다 읽은 책으로 독서 시작
- 여기 **쓰지 않고 그 기능의 인수 테스트가 보는 것**(남긴 문장이 있으려면 워커 결과와 되짚어 보기 완료가 필요하다):
  - review: `pending` 항목의 `remainingPhotoCount`가 임시 저장한 사진만큼 줄어드는 것(D06), 되짚어 보기를 마치면 `pending`의 review가 빠지는 것, `readingBooks`·상세의 `highlightCount`와 세션별 `highlightCount`가 남긴 문장 수
  - action: `pending`의 `type: "action"`(`suggestionCount`, 해보기 `finish`를 하면 빠짐), review·action이 섞일 때 끝난 시각 순서, 상세 `actionCount`, 책 삭제 때 해보기도 지워지는 것(`GET /actions?bookId=`)
  - highlights: `recentHighlights`(몇 개, 어떤 순서인지는 문서에 없다 — 그때 정한다), 책 삭제 때 문장도 지워지는 것(`GET /highlights?bookId=`), LIB-04의 "이 책의 문장" 목록
  - reminder: `todayReview`(문장이 있으면 하루 하나 고정, 그 문장을 지우면 null, RVW-04·P-RVW-03)
- 다른 해석: 지금은 쓸 수 없는 값도 지원 코드로 워커 결과를 흉내 내 여기서 테스트를 써 둔다. 그러면 지원 코드가 review·워커의 테이블 모양을 미리 정하게 되어 뺐다
- 사람의 답: (머지 전에 채운다)

### 해석 10 (LIB-01 이어서 하기의 사진 수)
- 문서: `reviewing`은 "사진 있음"으로 끝난 세션. `photoCount`가 등록한 사진인지 올라간 사진인지는 없다
- 이렇게 옮김: 등록(`POST /sessions/{id}/photos`)만 하고 파일을 올리지 않은 사진도 "사진 있음"으로 센다. 그래서 끝내면 `reviewing`이고 `pending`에 나온다. `photoCount`는 등록한 사진 수, 임시 저장이 없으니 `remainingPhotoCount`는 `photoCount`와 같다. `endedAt`은 `end`를 부른 서버 시각
- 다른 해석: 업로드 완료(`uploaded`)된 사진만 센다. 그러면 테스트가 사진 파일을 저장소에 올려야 하고 session-capture 지원 코드가 필요하다
- 사람의 답: (머지 전에 채운다)

### 해석 11 (다른 사용자의 책)
- 문서: conventions.md 에러 표 "다른 사용자의 리소스(있는지 알리지 않는다)" → `404 NOT_FOUND`, `403 FORBIDDEN`은 "다른 사용자의 리소스에는 쓰지 않는다"(auth·settings PR 머지 때 정해짐)
- 이렇게 옮김: 404 `NOT_FOUND`(공통 검사 `expectHiddenFromOtherUser`)
- 다른 해석: 없음(문서로 정해졌다)
- 사람의 답: 문서로 정해짐(conventions.md 에러 표). 확인만 해 주세요

### 해석 12 (P-DATA-02 책 삭제 때 함께 지우는 것)
- 문서: "사진·문장·해보기는 함께 지우고, 저장소의 사진 파일은 뒤에서 지운다". 세션은 적혀 있지 않다
- 이렇게 옮김: 그 책의 세션도 지운다(`GET /sessions/{id}` 404). 사진은 `PATCH /photos/{id}` 404로 본다(사진을 읽는 API 중 HTTP로 바로 부를 수 있는 것). 서재 이어서 하기에서도 빠진다. 저장소 파일 삭제는 뒤에서 일어나 HTTP로 볼 수 없어 테스트하지 않았다
- 다른 해석: 세션 기록은 남긴다(읽은 시간 통계용). 그러면 `GET /sessions/{id}`가 200이고 이어서 하기에서만 빠진다
- `reviewing` 세션이 있는 책은 지울 수 있다고 보았다(막는 것은 `open` 세션뿐)
- 사람의 답: (머지 전에 채운다)

### 해석 13 (동시 요청)
- 문서: 동시에 올 때는 없다
- 이렇게 옮김: 같은 책 추가가 동시에 와도, 두 책을 같은 이름으로 고치는 요청이 동시에 와도 "같은 책 두 권"은 생기지 않는다. 진 쪽은 409 `BOOK_DUPLICATE`(추가는 `details.bookId`가 만들어진 책)
- 다른 해석: 앱이 한 화면에서 한 번만 보내니 동시 중복은 막지 않아도 된다. 그러면 두 테스트를 뺀다
- 사람의 답: (머지 전에 채운다)

## 앱 확인 대상

| ID | 무엇 | 서버 테스트로 못 하는 이유 |
| --- | --- | --- |
| LIB-01 | "첫 책을 추가해 보세요" 빈 상태와 책 추가 버튼, 복습할 문장이 없으면 복습 카드를 숨김, 이어서 하기 처음 2개와 "N개 더 보기", "다 읽은 책 N"이 접힌 채로 있고 펼쳐서 누르면 S15, `openSession`이 있으면 S05로 | 화면 구성과 이동(서버는 값만 준다) |
| LIB-02 | 결번 | 삭제된 ID |
| LIB-03 | "이미 서재에 있어요" 안내와 그 책(`details.bookId`)으로 이동 | 화면 문구와 이동 |
| LIB-04 | 세션 목록의 날짜·분 표시, 이 책의 문장·해보기를 각각 `GET /highlights?bookId=`, `GET /actions?bookId=`로 불러 보여 줌 | 화면 구성. 두 목록 API는 highlights·action 인수 테스트 몫(해석 9) |
| LIB-05 | 삭제 전 확인 | 화면 흐름(서버는 확인 없이 지운다) |
| LIB-06 | "다시 읽는 중으로" 버튼, 같은 책일 때 LIB-03과 같은 안내 | 화면 구성 |

## 코드까지 읽을 테스트

- 인증·권한: 각 클래스의 `loginRequired`, `otherUsersBookIsHidden`(Lib04·05·06), `Lib01LibraryTest.otherUsersBooksAreNotShown`, `Lib03AddBookTest.duplicateIsPerUser`
- 동시 요청: `Lib03AddBookTest.concurrentDuplicatesCreateOneBook`, `Lib06EditBookTest.concurrentEditsCannotCreateDuplicate`
- 해석에 기댄 삭제 범위: `Lib05FinishOrDeleteBookTest.deleteRemovesSessionsAndPhotos`(해석 12)
- 커서 페이지(다음 기능들이 같은 도구를 쓴다): `Lib01LibraryTest.cursorPagesDoNotSkipOrRepeat`, `defaultLimitIsTwenty`, `maxLimitIsFifty`
- 지원 코드(새로 더함, 다른 기능도 쓸 것): `support/Books`(책 추가), `support/Sessions`(독서 시작·끝, 사진 등록 — 요청 모양은 session-capture 인수 테스트와 맞아야 한다)
