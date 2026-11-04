# Intent: 서재와 책, 커서 페이지네이션

## Problem

- 로그인과 계정은 되지만, 독서를 시작할 책이 서버에 없다. 서재(S03)·책 추가(S04)·책 상세(S15)를 그릴 API가 없다.
- 목록 API가 처음 생기는데 커서 페이지네이션(`?cursor&limit`, 최대 50, `conventions.md`)을 구현한 공통 도구가 없다.
- 옛 기획은 책 삭제가 무엇을 언제 지우는지(LIB-05, P-DATA-02), 서재에 읽는 책을 몇 권까지 주는지 정하지 않았다.
- 근거: 옛 기획 [`2026-10-30-library`](https://github.com/zzoe2346/chaekmeokja/blob/88ea99ea0a730da4da247c9806ae6c38a6310d2b/docs/work/2026-10-30-library/spec.md) LIB-01·03~06(이 폴더로 합치고 지웠다), 로드맵 3번

## Outcome

- 앱이 책을 추가·수정·다 읽음 표시·삭제하고, 서재와 책 상세를 그릴 수 있다.
- 다음 기능(session, review, action, highlights, reminder)이 `GET /library`·`GET /books/{id}`의 빈 값만 채우면 되고, 응답 모양은 바뀌지 않는다.
- 뒤의 목록 API는 공통 페이지네이션 도구를 가져다 쓴다.
- 책을 지운 순간부터 그 책의 데이터가 어디에도 보이지 않는다는 규칙이 생겨, 뒤의 모듈이 따른다.

## Done when

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| LIB-01 | 사용자는 서재에서 읽고 있는 책과 다 읽은 책 수를 본다 | `GET /library`가 읽는 책(최대 20권 + 전체 수)과 `finishedBookCount`를 준다. 다른 기능 값은 키만 있고 비어 있다(`null`, `[]`, `0`) |
| LIB-03 | 사용자는 제목과 저자를 입력해 책을 추가한다 | 제목 필수, 저자 선택. 앞뒤 공백·대소문자만 다른 같은 책이 있으면 `409 BOOK_DUPLICATE`와 그 책 ID. 동시에 두 번 보내도 책은 하나 |
| LIB-04 | 사용자는 책 하나를 모아 본다 | `GET /books/{id}`가 책 정보를 준다. `sessions`·`highlightCount`·`actionCount`는 키만 있고 비어 있다 |
| LIB-05 | 사용자는 책을 다 읽음으로 표시하거나 지운다 | 다 읽으면 서재의 읽는 책에서 빠진다. 지우면 `204`이고, 그 뒤 목록·상세·중복 검사에서 사라진다 |
| LIB-06 | 사용자는 책 정보를 고치고 다시 읽는 중으로 되돌린다 | 보낸 칸만 바뀐다. 다른 책과 같아지면 `409 BOOK_DUPLICATE` |
| — | 사용자는 책 목록을 넘겨 본다 | `GET /books?status=&cursor=&limit=`. 마지막 페이지는 `nextCursor: null`, `limit`은 최대 50 |
| — | 남의 책에는 닿지 않는다 | 다른 사용자의 책 ID로 조회·수정·삭제하면 `404 NOT_FOUND` |

## Out of scope

- `GET /library`의 `openSession`·`pending`·`todayReview`·`recentHighlights`, 책별 문장 수·세션 목록·해보기 수: 그 기능 때 채운다
- 세션이 열린 책 삭제 막기(`BOOK_HAS_OPEN_SESSION`), 다 읽은 책으로 독서를 시작하면 다시 읽는 중으로(SES-01): session-capture
- 책을 지울 때 세션·사진·문장·해보기·복습 행 지우기와 사진 파일 지우기: 그 표를 만드는 모듈이 이번에 정한 규칙대로 붙인다
- 지운 계정의 책 정리 예약 작업(P-DATA-01): 규칙만 정하고, session-capture 때 사진 정리와 함께 만든다
- 책 검색, 표지 이미지, ISBN 조회
- 앱 화면
