# Plan: 독서 세션 시작·끝·자동 종료

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `session` 모듈과 `reading_sessions` 표가 없다. 마이그레이션은 `V6__book.sql`까지.
- book: `Books`(읽는 책, 수), `BookDeleted`(동기 이벤트, 리스너 없음), `GET·PATCH /books/{id}`가 `sessions: []`를 비워 준다. library: `GET /library`의 `openSession: null`, `LibraryService.find`가 `readOnly` 트랜잭션.
- 열린 PR 없음. 먼저 머지돼야 하는 PR 없음.

## Shape

- 표 `reading_sessions`(`V7__reading_sessions.sql`): spec "데이터"의 칸, 부분 유일 인덱스 `(user_id) WHERE status='open'`, 상세 인덱스 `(book_id, started_at desc) WHERE status <> 'open'`.
- session 공개: `Sessions`(`openSession(userId)`, `recentEnded(userId, bookId, limit)`, `endedCount(userId, bookId)`), record `OpenSession`, `EndedSession`. 내부: `ReadingSession` 엔티티(`end(at)`, `autoEnd(limit)`), `SessionService`, `SessionController`, `BookDeleted` 리스너.
- book 공개에 더함: `Books.startReading(userId, bookPublicId, at)`(잠금 → `reading` → `last_read_at`, 없으면 404), `Books.find(userId, bookPublicId)`(상세용, 내부 ID 포함), `Books.publicId(bookId)`. 책 상세의 PATCH도 library가 응답을 모으도록 바꾸기 위한 공개 쓰기 메서드.
- library: `GET·PATCH /books/{bookId}` 응답을 만든다(`sessions`, `sessionTotal`). `find`는 만료 세션을 닫으므로 쓰기 트랜잭션으로.
- 정책: `session-auto-end-after: 6h`, `book-detail-sessions-limit: 20`(`/app-config`에 넣지 않음).
- 의존: library → session → book, library → book.

## Verify

- 전체: `cd server && ./gradlew test`
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.sessionreading.*'`, 단위 4는 `--tests 'com.chaekmeokja.acceptance.booklibrary.*' --tests 'com.chaekmeokja.ModularityTest' --tests 'com.chaekmeokja.ArchitectureRulesTest'`도

## Units

### 1. 책을 골라 독서를 시작하고, 보고, 끝낸다
- Depends on: none
- Done when: SES-01(시작), SES-02, SES-03, "남의 세션에는 닿지 않는다"
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V21, V22, V23
- Touches: session(새 모듈 api·application·domain), book 공개 인터페이스, 마이그레이션 V7, common 설정 없음
- Risk: 동시성, 시간, 권한
- Size: M

### 2. 끝내기를 잊은 세션은 6시간에 끝나 있다
- Depends on: 1
- Done when: SES-04
- Tests: V11, V12, V13, V14
- Touches: session application·domain, common 정책 설정
- Risk: 시간, 동시성
- Size: S

### 3. 앱을 열면 열린 세션으로 바로 간다
- Depends on: 2
- Done when: SES-01(`openSession`)
- Tests: V15
- Touches: session 공개 인터페이스, library application·api (모듈 경계를 넘음: library → session)
- Risk: none
- Size: S

### 4. 책 상세에서 그 책의 세션들을 본다
- Depends on: 3
- Done when: LIB-04
- Tests: V16, V17, V24
- Touches: book api(상세·PATCH 응답을 library로), book 공개 인터페이스, session 공개 인터페이스, library api·application, common 정책 설정
- Risk: 자원소모, 계약
- Size: M

### 5. 읽는 중인 책은 지워지지 않고, 지운 책의 세션은 사라진다
- Depends on: 2
- Done when: LIB-05
- Tests: V18, V19, V20
- Touches: session application(리스너), 문서(`data-model.md`, `screens.md`, `work/README.md`, `server/CLAUDE.md`)
- Risk: 동시성, 부분실패
- Size: S

## App-only

- 책 고르기 시트(S03), S05에서 독서 끝 말고는 나가지 못함
- 앱이 `startedAt`으로 타이머를 센다(SES-02)
- 앱을 열 때 `openSession`이 있으면 S05로 간다(SES-01)
- 책 상세 세션 날짜를 사용자 시간대로 보인다(LIB-04)

## Rejected

- API 단위로 자르기(표만, `/sessions`만): 혼자 테스트할 수 없다.
- 자동 종료를 단위 1에 넣기: 1이 커지고, 시간 규칙의 테스트(V11~V14)를 따로 보는 편이 리뷰가 쉽다.
- PATCH 응답을 book에 두고 `sessions: []`로 남기기: "GET과 같은 본문" 약속과 어긋난 값이 나간다.

## Deferred

- spec Deferred 그대로(CAP, 이벤트, 계정 정리 예약 작업, `highlightCount`, 20개 넘게 보기, 열린 세션 책의 PATCH `finished`)
