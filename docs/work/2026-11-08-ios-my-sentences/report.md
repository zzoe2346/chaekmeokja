# Report: 내 문장, 문장 상세, 복습 카드 화면

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 서명 주소로 그림을 받을 때 인증 미들웨어 없는 세션을 쓴다 (spec Decisions)
- design: 푸시 `highlightId`는 `hl_` 문자열만 받는다 (spec Decisions)
- design: 외 4개는 spec Decisions
- slice: 단위가 9개다. 문장 목록·상세(MY)와 복습 카드·기기 등록(RVW)은 서로 기다리지 않아 폴더를 둘로 나눴어야 했다

## Assumptions
- my-sentences-list: 화면 제목은 "내 문장", 탭 이름은 ①의 "문장" 그대로
- my-sentences-list: 새로 고침·다시 해 보기가 실패하면 보이던 목록을 비우고 불러오지 못함을 보인다. spec은 첫 쪽 실패만 정했다
- slice: 패키지 API(V57, V58)는 상세 단위에서 한꺼번에 더한다. V57이 ID 하나로 모든 함수를 보기 때문이다
- slice: 캔버스 보드(버전 1794114384-b0db)는 /slice에서 다시 읽지 않았다. spec이 문구와 모양을 적어 두었고 /build가 화면을 만들 때 읽는다

## Changes
- my-sentences-list: plan의 "`BooksAPI.books`의 `status`를 선택으로"를 따로 둔 `AllBooksAPI.allBooks(cursor:)`로 바꿨다. 있던 테스트 가짜(`BookListFakes`)가 `status` 필수 시그니처에 맞춰져 있다
- my-sentences-list: 패키지 `HighlightsAPI.list`는 `RawJSON.getJSON`으로 읽는다. 생성 코드가 `HighlightItem.book`(`anyOf: [$ref, null]`)을 뺀다. 쿼리 퍼센트 인코딩 도우미 `RawJSON.path`를 더했다
- my-sentences-list: 테스트 가짜의 `forEach`를 `for`로 바꾸는 포맷 준비 고침 커밋(판정 줄 그대로)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 뷰 `.task`가 취소되면(탭 전환, 줄이 화면 밖, 새로 고침 취소) 취소를 실패로 보여 오류 화면·"더 불러오지 못했어요"·개수 없는 머리 줄이 남는다 | Medium | fixed | 요청을 화면 모델이 가진 Task로 돌려 화면 취소와 떼었다 | my-sentences-list |
| 새로 고침이 실패하면 보이던 목록이 오류 화면으로 바뀐다 | Medium | kept | spec이 정하지 않았고 다시 해 보기로 돌아온다(Assumptions) | my-sentences-list |
| 책을 고른 뒤 늦게 온 책 목록이 개수를 바꿀 수 있다 | Medium | kept | 책 목록은 한 번만 받고 개수는 고른 `bookId`로 그때 센다. 단위 2에서 다시 본다 | my-sentences-list |
| 다음 쪽 `id`가 앞 쪽과 겹치면 줄이 중복된다 | Low | kept | 커서 방식이라 드물다 | my-sentences-list |
| 응답 항목 하나가 디코드에 실패하면 쪽 전체가 실패한다 | Low | kept | 계약 밖 응답이다 | my-sentences-list |

## Not tested
- my-sentences-list: 취소된 호출(탭 전환, 줄 사라짐, 새로 고침 취소), 책 목록 `nextCursor` 이어 받기(V4, 단위 2), `retryMore`가 다시 실패하는 경우
- my-sentences-list: 뷰 연결(문장 탭의 `MySentencesView`, 줄 `.task`의 `rowDidAppear`, 4줄 자르기, 다시 해 보기 버튼)
