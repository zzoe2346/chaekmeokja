# Plan: 서재와 책, 커서 페이지네이션

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `book`·`library` 패키지와 페이지네이션 도구는 없다. `ErrorCode`에 `BOOK_DUPLICATE`·`BAD_REQUEST`·`NOT_FOUND`·`VALIDATION_FAILED`, `IdPrefix.BOOK("bk")`, 인수 테스트 지원(`AcceptanceTest`, `Concurrently`, `TestClock`)은 있다.
- settings 단위 1~3(#50~#52)이 머지돼 main 마이그레이션은 `V4__user_agreements.sql`까지다. settings 단위 4(계정 삭제, `account_deletion_reasons` 마이그레이션, `/app-config` 칸)·5는 아직 PR 전이다. 열린 PR은 없다.

## Shape

- 새 표 `books`(마이그레이션 `V<다음 번호>__book.sql`, spec "데이터"의 칼럼·인덱스 그대로)
- book
  - `Book` 엔티티: `rename(...)`, `finish()`, `resume()`. 비교용 키는 `BookKey`(NFC → trim → 소문자)
  - `BookRepository.findByPublicIdAndUserId`, `…ForUpdate`, 목록 키셋 쿼리
  - 공개: `Books`(`readingBooks(userId, limit)`, `countByStatus(userId)`), `BookDeleted(bookId)` 이벤트
- library: `LibraryController` + `LibraryService`, 표 없음. `Books`만 부른다
- common
  - `CursorPage<T>`(`items`, `nextCursor`), `PageRequest`(cursor·limit 검증), `Cursor`(정렬 값 + public_id, base64url)
  - `PolicyProperties`에 `pageDefaultLimit`, `pageMaxLimit`, `libraryReadingBooksLimit`, `bookTitleMaxLength`, `bookAuthorMaxLength`. `AppConfigResponse`에 앞의 둘은 빼고 두 칸

## Verify

- 전체: `cd server && ./gradlew test` (Docker 필요)
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.booklibrary.*'`, 그리고 `ModularityTest`, `ArchitectureRulesTest`, `AppConfigApiTest`

## Units

### 1. 책을 추가하고 한 권을 본다
- Depends on: none. 단 settings 단위 4가 먼저 머지된다(아래 "순서")
- Done when: LIB-03, LIB-04, 남의 책(GET)
- Tests (`acceptance/booklibrary`)
  - `Lib03AddBookTest`
    - 201과 책 한 권의 모양, `GET /books/{id}`와 같다. 저자 없음·빈 문자열·공백만 → `author: null`
    - 제목 100자·한글 100자 통과, 101자·빈 값·공백만 422. 저자 100자 통과, 101자 422
    - `" 책 "`·`"책"`, `"Book"`·`"book"`, 저자 없음·빈 문자열은 409와 기존 `bookId`. 저자만 다르면 201. 다른 사용자의 같은 책 201
    - 같은 책 POST 다섯 개 동시 × 10회: 201 한 번, 책 하나
  - `Lib04BookDetailTest`: `sessions: []`, `highlightCount: 0`, `actionCount: 0`, `lastReadAt: null`. 남의 책·없는 ID 404
  - 둘 다 로그인 필요 401
  - `AppConfigApiTest`: `bookTitleMaxLength`·`bookAuthorMaxLength` 100
- Touches: book(api·application·domain), common(config·api), 마이그레이션 `books`, docs(`data-model.md` `BOOKS`·ERD, `conventions.md` `/app-config`)
- Risk: 동시성, 중복, 권한
- Size: M

### 2. 책 목록을 넘겨 본다
- Depends on: 1
- Done when: 목록 기준(페이지네이션), 남의 책(목록)
- Tests
  - `BookListTest`
    - 45권을 `limit=20`으로: 20·20·5, 마지막 `nextCursor: null`, 겹침·빠짐 없음, `created_at` 내림차순(`TestClock`으로 시각을 벌린다)
    - `status=finished`만, 없으면 둘 다, `status=done` 422
    - `limit` 0·51·`abc` 422, 50 통과, 없으면 20. 깨진 커서 400 `BAD_REQUEST`
    - 남의 책은 없다. 로그인 필요 401
  - common 단위 테스트: 커서를 감싸고 푼 값이 같다, 내부 bigint가 들어가지 않는다
- Touches: common(페이지네이션 도구), book(api·application·domain), docs(`conventions.md` 페이지네이션 줄)
- Risk: 자원소모, 권한
- Size: M

### 3. 서재에서 읽는 책과 다 읽은 책 수를 본다
- Depends on: 2(같은 순서를 쓴다)
- Done when: LIB-01
- Tests
  - `Lib01LibraryTest`
    - 책 없음: `readingBooks: []`, `readingBookTotal: 0`, `finishedBookCount: 0`, `openSession`·`todayReview` `null`, `pending`·`recentHighlights` `[]`, `pendingTotal` 0. 키는 모두 있다
    - 읽는 책 21권: 20권(`GET /books` 첫 20권과 같은 순서), `readingBookTotal: 21`
    - 다 읽은 책은 `readingBooks`에 없고 `finishedBookCount`에 센다(상태는 테스트 준비에서 DB로 바꾼다, PATCH는 단위 4)
    - 로그인 필요 401
  - `ModularityTest`: `library` → `book` 공개 인터페이스만, `book`은 `library`를 모른다
- Touches: library(api·application, 새 모듈), book(공개 `Books`, 모듈 경계를 넘는다), docs(`screens.md` S03, `server/CLAUDE.md` 패키지 구조)
- Risk: 변경, 자원소모
- Size: S

### 4. 책 정보를 고치고, 다 읽음과 다시 읽는 중으로 바꾼다
- Depends on: 3(`/library`로 확인한다)
- Done when: LIB-06, LIB-05(다 읽음), 남의 책(PATCH)
- Tests
  - `Lib06EditBookTest`
    - 칸 하나씩 보내면 200이고 본문이 `GET /books/{id}`와 같다. 나머지는 그대로
    - `finished` → `/library`에서 빠지고 `finishedBookCount` +1, `reading` → 돌아온다. 같은 값 다시 200
    - `title: null`·101자 422, `author: null`·`""` → 지워짐, `status: "done"` 422
    - 다른 책과 같아지는 제목 409이고 그대로
    - 제목 PATCH와 상태 PATCH 동시 × 10회, 모두 반영
    - 남의 책·없는 ID 404이고 그 책은 그대로. 로그인 필요 401
- Touches: book(api·application·domain)
- Risk: 동시성, 권한
- Size: M

### 5. 책을 지운다
- Depends on: 4
- Done when: LIB-05(삭제), P-DATA-02(이번 몫), 남의 책(DELETE)
- Tests
  - `Lib05DeleteBookTest`
    - 204, 그 뒤 상세 404, 목록·`/library`에 없다, 같은 제목으로 다시 추가 201, 다시 지우면 404
    - 남의 책·없는 ID 404이고 그 책은 그대로. 로그인 필요 401
  - book 통합 테스트: 테스트용 리스너가 `BookDeleted`를 같은 트랜잭션에서 받는다. 리스너가 예외를 던지면 `books` 행이 남는다
- Touches: book(api·application·domain, 공개 이벤트 `BookDeleted`)
- Risk: 부분실패, 데이터노출, 권한
- Size: S

### 순서

- settings 단위 4(마이그레이션 하나, `conventions.md` `/app-config`, `data-model.md`)가 먼저 머지된다(spec "데이터").
- `/build`는 그 전에 시작해도 된다. 단위 1은 최신 main 위에서 그때 빈 번호로 마이그레이션 이름을 정하고(지금은 `V5`, settings 단위 4가 먼저 들어가면 `V6`), settings가 머지되면 스택을 main 위로 다시 올려 번호와 `/app-config`·ERD 줄을 맞춘다. 단위 1은 settings 단위 4 다음에 머지한다.
- `work/README.md`의 library·settings 줄 지우기와 `2026-10-30-library/`·`2026-10-30-settings/` 지우기는 이 폴더를 머지하는 docs PR(이 브랜치)에서 한다.

## App-only

none (화면은 iOS 때, spec Deferred)

## Rejected

- 페이지네이션 도구만 하는 앞 단위: HTTP 입구가 없어 혼자 인수 테스트를 못 한다. 첫 목록 API(단위 2)와 함께 둔다
- 표·API 계층으로 자르기: 단위가 기능 하나를 끝까지 꿰뚫지 못한다
- PATCH와 DELETE 합치기: 동시성과 부분실패가 한 PR에 섞여 리뷰 초점이 흐려진다
- book 마이그레이션을 `V6`으로 미리 잡고 `V5`를 settings에 남겨 두기: 먼저 머지되면 Flyway가 순서 밖 번호로 멈춘다(`outOfOrder` 꺼짐)

## Deferred

- spec Deferred 그대로(`/library` 다른 칸, `BOOK_HAS_OPEN_SESSION`, SES-01, `last_read_at` 고치기, 삭제 리스너와 사진 파일, 계정 정리 예약 작업, 다 읽은 책 순서, 화면)
- 로그·이벤트에 제목·저자를 남기지 않는 것은 테스트가 아니라 각 PR의 Review focus로 본다

## Changes

- docs: 옛 `2026-10-30-library`의 남길 내용(화면 동작, 다른 기능이 채울 칸, LIB-02 결번)과 옛 `2026-10-30-settings`에만 있던 P-DATA-02를 spec으로 옮기고 두 폴더를 지웠다(사람 결정, 로드맵 3번 "시작 전에"). 지운 폴더를 가리키던 링크(머지된 `2026-11-04-user-settings` 포함)는 내용은 두고 지우기 직전 커밋(`88ea99e`)의 고정 주소로 바꿨다
- 2(목록): `status` 거르기 테스트에 다 읽은 책이 필요해, 단위 3에 두려던 DB 도우미(`AcceptanceTest.markBookFinished`)를 여기서 만들었다. PATCH가 생기는 단위 4에서 API로 바꾸고 지운다
- 2(목록): 같은 시각 책의 `public_id` 순서를 바이트 순서(`COLLATE "C"`)로 정했다. DB 기본 로캘 순서는 대소문자를 섞어 커서가 가리키는 순서와 앱이 기대할 순서가 어긋날 수 있다. 아직 main 밖인 `V6__book.sql`의 목록 인덱스를 이 층에서 고쳤다
