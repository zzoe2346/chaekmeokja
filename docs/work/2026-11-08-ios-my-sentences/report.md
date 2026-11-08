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
- slice: `BooksAPI.books`의 `status`를 선택 값으로 바꾼다. spec이 "`status` 없이 부른다"고 했고 지금 시그니처는 필수다 (①의 서재 호출은 그대로 값을 넘긴다)
- slice: 패키지 API(V57, V58)는 상세 단위에서 한꺼번에 더한다. V57이 ID 하나로 모든 함수를 보기 때문이다
- slice: 캔버스 보드(버전 1794114384-b0db)는 /slice에서 다시 읽지 않았다. spec이 문구와 모양을 적어 두었고 /build가 화면을 만들 때 읽는다

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
