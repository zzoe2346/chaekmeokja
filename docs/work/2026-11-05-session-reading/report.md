# Report: 독서 세션 시작·끝·자동 종료

plan: [plan.md](plan.md) · 스택: #<첫 PR>~#<마지막 PR>

## Assumptions

- slice: `PATCH /books/{bookId}` 응답도 library가 모은다. spec은 GET 컨트롤러만 옮긴다고 했지만, book-library spec이 PATCH 응답을 "GET과 같은 본문"으로 정해 두어 같이 옮긴다(칸만 늘고 URL·기존 칸은 그대로)
- slice: `LibraryService.find`를 쓰기 트랜잭션으로 바꾼다. `Sessions.openSession`이 만료 세션을 UPDATE로 닫아서 읽기 전용 트랜잭션에서는 실패한다
- slice: `BookDeleted` 리스너의 "만료 세션 닫기"는 그 책의 세션만 닫는다. 이벤트에 사용자 ID가 없고, 그 책의 409 판단에는 그 책의 세션만 필요하다
- slice: V24(모듈 방향)는 library가 session을 마지막으로 더 쓰는 단위 4에 둔다

## Changes

## Not tested

## Left over
