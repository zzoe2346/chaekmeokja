# Spec: 해보기 목록·상세와 책 상세 화면

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-start-library](../2026-11-08-ios-start-library/spec.md)
depends: 2026-11-08-ios-start-library (AppModel, 탭, 서재 화면, BooksAPI·LibraryAPI, 상대 날짜), 2026-11-08-ios-my-sentences (S13 문장 상세 화면과 그 해보기 줄)
roadmap: none
linear: SEO-50
screens: v2-MyActions, v2-MyActionsUndo, v2-MyActionsEmpty, v2-ActionDetail, v2-ActionDetailDeleted, v2-BookDetail, v2-BookMenu, v2-BookDelete, v2-BookAddDuplicate (캔버스 버전 1794114384-b0db)

## Design

API 계약은 바꾸지 않는다. 서버 코드도 바꾸지 않는다. 앱과 `APIClient` 패키지만 고친다.

### 놓는 곳

```
ios/Chaekmeokja/Features/
├── Actions/      ActionListView(S14), ActionListModel, ActionRow, UndoBanner
├── ActionDetail/ ActionDetailView(S18), ActionDetailModel
├── BookDetail/   BookDetailView(S15), BookDetailModel, BookEditSheet
├── Library/      (고침) 읽는 책 카드·다 읽은 책 줄 누르기
├── BookAdd/      (고침) 같은 책 안내의 "책 보기"
└── HighlightDetail/ (④가 만든 S13, 고침) 해보기 줄 누르기
ios/Packages/APIClient/Sources/APIClient/Features/
├── ActionsAPI    list(status:bookId:cursor:limit:), detail(id:), update(id:content:status:), delete(id:), restore(id:)
└── BooksAPI      (고침) detail(id:), update(id:title:author:status:), delete(id:), add의 같은 책 오류에 bookId
```

- 화면 모델은 `Features/`의 프로토콜만 받는다(ADR 0030). `AppModel`과 탭 구조는 ①을 따른다.
- 탭마다 자기 `NavigationStack`을 갖는다. 경로 값: 서재 탭 `.book(id)`, `.action(id)`, `.highlight(id)` / 해보기 탭 `.action(id)`, `.highlight(id)`, `.book(id)` 없음.
- S13 화면(`HighlightDetailView(id:)`)은 ④의 것을 그대로 쓴다.

### S14 해보기 (MY-06, MY-09)

- 머리 "해보기". 그 아래 "해볼 것 N"(`counts.todo`)과 카드 하나에 해볼 것 줄들. 그 아래 접힌 "해본 것 M"(`counts.done`) 줄. 펼치면 해본 것 줄들.
- 한 줄(`v2-MyActions`): 왼쪽 동그라미 체크, 문구(굵게), 첫 출처 문장(“…”로 감싸고 한 줄), 아래 왼쪽 책 제목, 오른쪽 상대 날짜(해볼 것은 `savedAt`, 해본 것은 `doneAt`, ①의 규칙). 첫 출처가 지운 문장(`deleted: true`)이면 "지운 문장".
- 불러오기: `GET /actions?status=todo&limit=20`. 끝에 닿으면 `nextCursor`로 다음 쪽. 해본 것은 펼칠 때 처음 `GET /actions?status=done&limit=20`, 같은 방식으로 다음 쪽.
- 다시 불러오기: 해보기 탭이 보일 때마다, 당겨서 새로 고침. 첫 쪽만 다시 부르고 펼침 상태는 둔다.
- 체크: 해볼 것의 동그라미 → `PATCH {status: "done"}`. 200이면 그 줄은 체크와 취소선으로 바뀌고 자리에 남는다. 다음 다시 불러오기 때 해본 것으로 옮긴다. 체크한 줄을 다시 누르면 `PATCH {status: "todo"}`. 해본 것의 체크를 누르면 `todo`로 바꾸고 같은 규칙.
- 줄을 누르면 S18.
- 빈 상태(`v2-MyActionsEmpty`): `counts.todo`와 `counts.done`이 모두 0. "아직 해볼 것이 없어요" / "독서를 마치면 남긴 문장으로 해볼 만한 것을 제안해 드려요".
- `counts.todo`가 0이고 `counts.done`이 1 이상: "해볼 것 0"과 빈 카드 없이, 해본 것 줄을 펼친 채 보인다.
- 오류: 불러오기 연결 실패·서버 오류 → ①의 `v2-LoadError` 모양 "해보기를 불러오지 못했어요" / "잠시 뒤에 다시 해 주세요" / "다시 해 보기". 체크 실패 → 줄을 그대로 두고 아래 띠에 "바꾸지 못했어요. 다시 해 주세요".

### 지우기와 실행 취소 (MY-09)

- 줄을 왼쪽으로 밀면 빨간 "삭제"(`v2-MyActions` 셋째 줄). 누르면 `DELETE /actions/{id}`. 204면 줄을 빼고 `counts`를 1 줄인다.
- 지운 뒤 탭 바 위에 띠(`v2-MyActionsUndo`) "해보기를 지웠어요" + "실행 취소". 띠는 4초 뒤 사라진다. 다른 줄을 지우면 띠는 새 해보기를 가리킨다(앞 것의 실행 취소는 사라진다).
- 실행 취소 → `POST /actions/{id}/restore`. 200이면 첫 쪽을 다시 불러 그 줄이 제자리에 보인다. 410 `RESTORE_EXPIRED` → 띠를 "되살리지 못했어요"로 바꾸고 2초 뒤 숨긴다. 연결 실패 → 같은 띠 문구.
- DELETE 실패(연결, 5xx) → 줄을 되돌리고 "지우지 못했어요. 다시 해 주세요". 404 → 줄을 빼고 띠는 띄우지 않는다(이미 없는 해보기).
- S18의 "삭제"도 같은 DELETE를 부르고, 204면 앞 화면으로 돌아가 그 화면에 같은 띠를 띄운다.

### S18 해보기 상세 (MY-07, MY-08, MY-05 표시)

- `GET /actions/{id}`. 위 카드(`v2-ActionDetail`): 머리 "해볼 것" 또는 "해본 것", 오른쪽 "눌러서 고치기", 문구, 아래 "M월 d일에 저장했어요"(해본 것이면 "M월 d일에 해봤어요"). 날짜 모양은 ①의 상대 날짜 중 날짜 칸 규칙(해가 다르면 연도).
- 고치기: 카드를 누르면 문구가 글 입력으로 바뀌고 "저장"·"취소". 저장은 앞뒤 공백을 지운 문구가 1자 이상이고 `actionContentMaxLength`(app-config) 이하일 때만 켜진다(글자 수). `PATCH {content}` 200 → 새 문구. 422 → 서버 `message`, 입력 그대로. 연결 실패 → "인터넷에 연결되어 있지 않아요".
- "이 해보기가 나온 문장": `sources`마다 카드 한 장. 문장, 아래 "[책 제목] N쪽"(쪽 없으면 제목만), 오른쪽 화살표. 누르면 S13(`highlightId`). `deleted: true`면 회색 "지운 문장"과 책·쪽만, 화살표 없고 누르기 없음(`v2-ActionDetailDeleted`).
- 아래 버튼: `todo`면 "해봤어요" → `PATCH {status: "done"}`. `done`이면 "해볼 것으로 되돌리기" → `PATCH {status: "todo"}`. 200 → 카드 머리와 날짜를 바꾼다. 요청 중에는 꺼진다.
- "삭제" → 위 "지우기와 실행 취소".
- 404(지웠거나 없는 해보기) → "이 해보기를 찾을 수 없어요"와 돌아가기만.

### S15 책 상세 (LIB-04, LIB-05, LIB-06)

- `GET /books/{id}`, `GET /highlights?bookId={id}&limit=3`, `GET /actions?bookId={id}&status=todo&limit=3`, `GET /actions?bookId={id}&status=done&limit=3`을 함께 부른다.
- 머리(`v2-BookDetail`): 회색 책 자리(표지 API가 없다), 상태 칩("읽는 중" / "다 읽음"), 제목, 저자(없으면 줄 없음). 오른쪽 위 "더 보기" 버튼.
- "독서 기록": `sessions`마다 줄. 왼쪽 위 `startedAt` 날짜 "M월 d일"(해가 다르면 "yyyy년 M월 d일"), 아래 "문장 N개", 오른쪽 읽은 분(`readSeconds`를 60으로 나눠 내림, 1분 미만은 "1분 미만"). `sessionTotal`이 받은 수보다 크면 끝에 "최근 N번만 보여요" 줄(N = 받은 수). 세션이 없으면 칸을 숨긴다.
- "이 책의 문장": 최대 3줄, 줄마다 문장과 "N쪽". 누르면 S13. `highlightCount`가 보인 수보다 크면 끝에 "문장 N개 모두 보기" → ④의 문장 목록을 이 책으로 거른 채 연다(④의 책 거르기). 0개면 칸을 숨긴다.
- "이 책의 해보기": 해볼 것 먼저, 그다음 해본 것, 합쳐 최대 3줄. 줄마다 문구와 "해볼 것"·"해본 것". 누르면 S18. `actionCount`가 보인 수보다 크면 "해보기 N개 모두 보기" → S14와 같은 목록 화면을 `bookId`로 거른 채 연다(머리는 책 제목, 탭 바 없음). 0개면 칸을 숨긴다.
- 더 보기 메뉴(`v2-BookMenu`): "제목과 저자 고치기", 상태가 `reading`이면 "다 읽음으로 표시", `finished`면 "다시 읽는 중으로", 빨간 "책 지우기".
- 고치기 시트: ①의 책 추가 시트와 같은 칸·길이 규칙, 처음 값은 지금 제목·저자, 버튼 "저장". `PATCH {title, author}`(저자가 비면 `author: null`로 지운다). 200 → 시트 닫고 머리를 바꾼다. 409 `BOOK_DUPLICATE` → 제목 아래 "이미 서재에 있는 책이에요". 422 → 서버 `message`.
- 상태 바꾸기: `PATCH {status}` 200 → 칩과 메뉴 글을 바꾼다.
- 지우기: 확인(`v2-BookDelete`) "이 책을 지울까요?" / "이 책에서 남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요." / "취소"·"지우기". 지우기 → `DELETE /books/{id}`. 204 → 서재로 돌아간다. 409 `BOOK_HAS_OPEN_SESSION` → 알림 "읽고 있는 세션이 있어요" / "독서를 끝낸 뒤에 지울 수 있어요" / "확인", 책은 그대로. 404 → 서재로 돌아간다.
- 책을 고치거나, 상태를 바꾸거나, 지우면 서재는 다음에 보일 때 `GET /library`를 다시 부른다(①의 다시 불러오기에 "책 상세에서 바꾼 뒤"를 더한다).
- 불러오기 실패 → `v2-LoadError` 모양 "책을 불러오지 못했어요". `GET /books/{id}` 404 → "이 책을 찾을 수 없어요"와 돌아가기만.
- S15에서 S18로 갔다가 돌아오면 해보기 칸을 다시 부른다.

### 서재와 책 추가에서 가기 (LIB-01, LIB-03)

- ①의 서재: "읽고 있는 책" 카드, "읽는 책 N권 모두 보기"로 펼친 줄, "다 읽은 책" 줄을 누르면 S15.
- ①의 책 추가 시트: 409 `BOOK_DUPLICATE`의 문구 오른쪽에 "책 보기" 링크를 더한다. 누르면 시트를 닫고 서재 탭 경로에 `.book(details.bookId)`를 넣는다.
- `BooksAPI.add`는 409 `BOOK_DUPLICATE`일 때 본문 `details.bookId`를 읽어 `BookAddError.duplicate(existingBookId:)`를 던진다. `details`가 없거나 깨졌으면 `existingBookId: nil`이고 "책 보기"를 그리지 않는다.

### S13 ↔ S18 (MY-07)

- S18의 출처 카드 → 같은 탭 경로에 `.highlight(id)`.
- ④의 S13 "이 문장에서 나온 해보기" 줄 → `.action(id)`. 이 폴더가 ④의 줄에 누르기를 붙인다.

## Decisions

- S13으로 가고 오는 누르기(S18 출처, S15 문장, S13 해보기)는 이 폴더가 붙인다. ④ intent "Out of scope"와 맞춘다(사람이 정함). 그래서 depends에 ④를 적는다.
- 같은 책 안내에서 S15로 가는 길은 시안에 없는 "책 보기" 링크로 더한다(사람이 정함, intent Q2). 책 ID는 409 `details.bookId`로 얻는다(book-library spec "같은 책"). 버린 것: 목록에서 같은 제목 찾기(서버의 비교 키와 어긋날 수 있다).
- 읽는 책 카드도 S15로 간다(사람이 정함, intent Q1).
- `BooksAPI.add`의 같은 책 오류에 `existingBookId`를 더한다. `APIError`에 `details`를 일반으로 더하지 않는다(쓰는 곳이 이것 하나다).
- 체크한 해볼 것은 그 자리에서 취소선으로 남고 다시 불러올 때 옮긴다. 누르자마자 사라지면 잘못 누른 것을 되돌릴 곳이 사라진다(`v2-MyActions` 둘째 줄).
- 실행 취소 띠 4초, 실패 띠 2초는 화면 표시 시간이다. 서버가 되살리기를 받는 시간(`actionRestoreSeconds`, 600초)과 다르고 정책 값이 아니라 코드 상수로 둔다(action-suggest spec "화면 규칙은 앱 몫").
- 띠는 하나만 둔다. 마지막에 지운 해보기만 되살릴 수 있다. 여럿을 쌓으면 띠가 탭 바를 가린다.
- 되살린 뒤에는 첫 쪽을 다시 불러 순서를 서버에 맡긴다. 앱이 제자리를 계산하지 않는다.
- 해보기 탭은 보일 때마다 첫 쪽을 다시 부른다. 해보기는 세션 흐름(③)에서 생겨 탭 밖에서 바뀐다. 서재와 달리 캐시가 없어 가볍다.
- 책 상세의 문장·해보기는 미리보기 3줄과 "모두 보기"로 한다(시안). 해보기 "모두 보기"는 S14 목록 화면에 `bookId`를 준 것을 다시 쓴다. 새 화면을 만들지 않는다.
- 책 상세의 해보기는 해볼 것 3개, 해본 것 3개를 따로 받아 앞에서 3개만 그린다. `GET /actions`는 상태 하나만 받는다.
- 세션 줄의 읽은 분은 내림한다. 59초를 "1분"으로 보이지 않는다.
- 책 지우기 확인은 시안 문구 그대로다. 열린 세션이면 서버 409를 받아 안내한다. 앱이 미리 막지 않는다(열린 세션은 ②가 갖는다).
- 지운 책의 사진이 ②의 업로드 큐에 남아 있을 수 있다. 이 폴더는 큐를 건드리지 않는다. 올리기가 404를 받으면 ②의 큐가 그 항목을 버린다고 본다(②에 알림). (위험: 데이터정합, 묻지 않음)
- 같은 버튼을 두 번 누르는 것: "해봤어요"·"저장"·"지우기"는 요청 중 꺼진다. 줄 체크는 그 줄의 요청이 끝날 때까지 다시 받지 않는다. (위험: 중복, 묻지 않음)
- 출처 문장을 지웠으면 `deleted: true`를 보고 "지운 문장"을 그린다. 그 문장 본문은 응답에 없다(highlight-my-sentences spec).
- 로그에 해보기 문구와 문장 본문을 쓰지 않는다. 오류 값의 설명에도 넣지 않는다. (위험: 데이터노출, 묻지 않음)
- 기능 ID는 기존 MY·LIB를 쓴다. S18 ↔ S13 이동은 `screens.md` 이동 표대로 MY-07이다.
- Dependencies: none

<!-- Verify 다시 보기(verify-reviewer): Missing 4·Weak 5 모두 받아들여 V4b·V5b·V9b·V10b·V13b·V14b·V17b·V19b·V22b·V26b·V28b를 더함 -->
<!-- 읽음: ①(ios-start-library) spec, ④(ios-my-sentences) intent(커밋 전, 범위 맞춤), action-suggest spec GET·PATCH·DELETE·restore /actions·report Changes·Assumptions, book-library spec GET·PATCH·DELETE /books/{id}·같은 책 details.bookId, session-reading spec 책 상세 sessions·sessionTotal, highlight-my-sentences spec 출처 deleted, openapi.yaml ActionView·SuggestionsViewSource·BookDetailResponse·AppConfig policies, conventions.md 에러 코드(BOOK_HAS_OPEN_SESSION, RESTORE_EXPIRED), screens.md S14·S15·S18·이동, design-system.md 아이콘·카드, APIError.swift, ios/CLAUDE.md, 캔버스 보드 9장(버전 1794114384-b0db) -->

## Verify

- 해보기 목록 (MY-06)
  - V1 (MY-06) `GET /actions?status=todo` 3개, `counts {todo: 3, done: 4}` → "해볼 것 3", 줄 3개, 접힌 "해본 것 4". 해본 것 목록 요청 0번 / 펼침 → `status=done&limit=20` 1번, 줄 4개
  - V2 (MY-06) 한 줄: 문구, 첫 출처 “문장”, 책 제목, `savedAt` 상대 날짜 / 첫 출처 `deleted: true` → "지운 문장" / 해본 것 줄의 날짜는 `doneAt`
  - V3 (MY-06) 첫 쪽 20개, `nextCursor` "c1" → 끝에 닿음 → `cursor=c1` 1번 더, 줄 합 = 두 쪽 합. 대조군: `nextCursor` null → 더 부르지 않음
  - V4 (MY-06) 체크 → `PATCH {status: "done"}` 1번, 200 → 그 줄 체크·취소선, 해볼 것 목록에 남음. 다시 불러오기 → 해볼 것에 없고 해본 것에 있음. 대조군: PATCH 500 → 체크 없음, 띠 "바꾸지 못했어요. 다시 해 주세요"
  - V4b (MY-06) 체크해 둔 줄을 다시 누름 → `PATCH {status: "todo"}` 1번, 200 → 체크·취소선 없음 / 해본 것 줄의 체크를 누름 → `{status: "todo"}` 1번
  - V5 (MY-06) 응답 전 같은 줄을 두 번 체크 → PATCH 1번
  - V5b (MY-06) A 줄 응답 전에 B 줄을 체크 → B의 PATCH 1번(A와 합쳐 2번). 줄 하나만 막는다
  - V6 (MY-06) `counts {0, 0}` → 빈 상태 문구 두 줄 / `counts {0, 2}` → 빈 상태 아님, "해볼 것 0", 해본 것 펼침
  - V7 (MY-06) 해보기 탭 처음 보임 → todo 첫 쪽 1번 / 서재 탭에 갔다 돌아옴 → 1번 더 / 당겨서 새로 고침 → 1번 더
  - V8 (MY-06) 목록 연결 실패 → "해보기를 불러오지 못했어요", 다시 해 보기에 200 → 줄
- 지우기와 실행 취소 (MY-09)
  - V9 (MY-09) 밀어서 삭제 → `DELETE /actions/{id}` 1번, 204 → 줄 없음, "해볼 것 2", 띠 "해보기를 지웠어요"
  - V9b (MY-09) 해본 것 줄(`counts {todo: 3, done: 4}`) 삭제 204 → "해본 것 3", "해볼 것 3" 그대로
  - V10 (MY-09) 실행 취소 → `POST …/restore` 1번, 200 → todo 첫 쪽 1번 더, 그 줄이 있음 / 410 `RESTORE_EXPIRED` → 띠 "되살리지 못했어요", 줄 없음
  - V10b (MY-09) restore 연결 실패 → 띠 "되살리지 못했어요", 고정 시계로 2초 지남 → 띠 없음. 대조군: 1초 → 띠 있음
  - V11 (MY-09) 고정 시계로 4초 지남 → 띠 없음, restore 0번. 대조군: 3초 → 띠 있음
  - V12 (MY-09) A를 지우고 바로 B를 지움 → 띠 하나, 실행 취소 → restore가 B에만 1번, A에는 0번
  - V13 (MY-09) DELETE 연결 실패 → 줄 되돌아옴, "지우지 못했어요. 다시 해 주세요", 띠 없음 / DELETE 404 → 줄 없음, 띠 없음
  - V13b (MY-09) DELETE 500 → 줄 되돌아옴, "지우지 못했어요. 다시 해 주세요", 띠 없음
- 해보기 상세 (MY-07, MY-08)
  - V14 (MY-07) `todo` 상세 → 머리 "해볼 것", 문구, "10월 24일에 저장했어요", 출처 카드에 문장과 "[책 제목] 132쪽", 버튼 "해봤어요" / `done` → 머리 "해본 것", "M월 d일에 해봤어요", 버튼 "해볼 것으로 되돌리기" / 출처 `page` null → "[책 제목]"
  - V14b (MY-07) `savedAt` 2026-10-23T16:00:00Z, 기기 시간대 Asia/Seoul → "10월 24일에 저장했어요" / 같은 값, 시간대 UTC → "10월 23일에 저장했어요" / 고정 시계 2026년, `savedAt` 2025-12-30T03:00:00Z → "2025년 12월 30일에 저장했어요"
  - V15 (MY-07) 출처 `deleted: true` → "지운 문장", 그 카드를 눌러도 경로에 더하지 않음. 대조군: `deleted: false` 카드 → 경로에 `.highlight(highlightId)`
  - V16 (MY-07) 상세 404 → "이 해보기를 찾을 수 없어요"
  - V17 (MY-08) 문구 고치기: "  새 문구  " → `PATCH` 본문 `{content: "새 문구"}`, `status` 키 없음, 200 → 새 문구 / 공백만 → 저장 꺼짐 / `actionContentMaxLength`(5로 둠) 5자 → 켜짐, 6자 → 꺼짐 / 422 → 서버 `message`, 입력 그대로
  - V17b (MY-08) `PATCH {content}` 연결 실패 → "인터넷에 연결되어 있지 않아요", 입력 그대로, 저장 다시 켜짐
  - V18 (MY-08) "해봤어요" → `PATCH {status: "done"}`, 200 → 머리 "해본 것", 버튼 "해볼 것으로 되돌리기" / 다시 누름 → `{status: "todo"}`. 응답 전 두 번 누름 → PATCH 1번
  - V19 (MY-09) 상세의 삭제 → DELETE 1번, 204 → 앞 화면으로 돌아감, 그 화면에 띠
  - V19b (MY-09) 상세의 삭제 DELETE 500 → 상세에 그대로, "지우지 못했어요. 다시 해 주세요", 앞 화면에 띠 없음
- 책 상세 (LIB-04, LIB-05, LIB-06)
  - V20 (LIB-04) 책 상세 열기 → `GET /books/{id}` 1번, `GET /highlights?bookId=…&limit=3` 1번, `GET /actions?bookId=…&status=todo&limit=3` 1번, `status=done&limit=3` 1번
  - V21 (LIB-04) 머리: `status: reading` → 칩 "읽는 중" / `finished` → "다 읽음" / `author: null` → 저자 줄 없음
  - V22 (LIB-04) 세션 `readSeconds` 2520 → "42분" / 119 → "1분" / 30 → "1분 미만" / `startedAt` 2026-11-07 → "11월 7일", 2025-12-30 → "2025년 12월 30일" / `sessions` 20개, `sessionTotal` 25 → "최근 20번만 보여요". 대조군: `sessionTotal` 20 → 그 줄 없음 / `sessions` [] → 독서 기록 칸 없음
  - V22b (LIB-04) 세션 `startedAt` 2026-11-06T16:00:00Z, 시간대 Asia/Seoul → "11월 7일" / 시간대 UTC → "11월 6일"
  - V23 (LIB-04) 문장 3줄, `highlightCount` 12 → "문장 12개 모두 보기", 누르면 ④ 문장 목록이 `bookId`로 거름 / `highlightCount` 3 → 모두 보기 없음 / 0 → 칸 없음. 문장 줄을 누름 → `.highlight(id)`
  - V24 (LIB-04) 해볼 것 2개, 해본 것 3개, `actionCount` 5 → 줄 3개(해볼 것 2, 해본 것 1 순), "해보기 5개 모두 보기", 누르면 목록이 `bookId`로 부름. 줄을 누름 → `.action(id)` / `actionCount` 0 → 칸 없음
  - V25 (LIB-04) `GET /books/{id}` 404 → "이 책을 찾을 수 없어요" / 연결 실패 → "책을 불러오지 못했어요"
  - V26 (LIB-05) 고치기 시트: 처음 값이 지금 제목·저자. 저자를 비우고 저장 → `PATCH` 본문 `title`, `author: null`. 200 → 머리 제목이 바뀜 / 409 `BOOK_DUPLICATE` → "이미 서재에 있는 책이에요", 시트 그대로 / 제목 공백만 → 저장 꺼짐
  - V26b (LIB-05) 저자 "김 작가"로 저장 → 본문 `author: "김 작가"` / 422 → 서버 `message`, 시트 그대로
  - V27 (LIB-06) `reading` 책 메뉴 → "다 읽음으로 표시", 누름 → `PATCH {status: "finished"}`, 200 → 칩 "다 읽음", 메뉴는 "다시 읽는 중으로" / 그것을 누름 → `{status: "reading"}`
  - V28 (LIB-05) 지우기 → 확인 문구가 보임, 취소 → DELETE 0번 / 지우기 → DELETE 1번, 204 → 서재로 돌아감, 서재가 보일 때 `GET /library` 1번 더 / 409 `BOOK_HAS_OPEN_SESSION` → "읽고 있는 세션이 있어요", 책 상세 그대로 / 응답 전 지우기를 두 번 → DELETE 1번
  - V28b (LIB-05) DELETE 404 → 서재로 돌아감, 알림 없음. 대조군: 409 `BOOK_HAS_OPEN_SESSION` → 책 상세에 남음
  - V29 (LIB-05·06) 이름 고치기·상태 바꾸기 뒤 서재로 돌아감 → `GET /library` 1번 더. 대조군: 책 상세를 열고 아무것도 바꾸지 않고 돌아감 → 더 부르지 않음
  - V30 (LIB-04) S18로 갔다가 돌아옴 → 해보기 두 요청을 1번씩 더
- 서재와 책 추가에서 가기 (LIB-01, LIB-03)
  - V31 (LIB-01) 읽는 책 카드 누름 → `.book(그 책 id)` / "모두 보기"로 펼친 읽는 책 줄 → 같음 / 다 읽은 책 줄 → 같음
  - V32 (LIB-03) `POST /books` 409, 본문 `details.bookId` "bk_1" → `BookAddError.duplicate(existingBookId: "bk_1")`, 문구와 "책 보기". 누름 → 시트 닫힘, 서재 경로 끝이 `.book("bk_1")`. 대조군: 409에 `details` 없음 → `existingBookId` nil, "책 보기" 없음
- S13 ↔ S18 (MY-07)
  - V33 (MY-07) ④의 S13에서 해보기 줄 누름 → 경로 끝 `.action(그 id)`
- 위험
  - V34 (MY-06·07·08) V2·V14·V17 시나리오 뒤 화면 모델 상태와 오류 값의 `String(describing:)` 중 오류 값 → 해보기 문구와 출처 문장 본문을 포함하지 않는다

## Deferred

- `v2-BookAddDuplicate`의 "책 보기"는 시안에 없다. 캔버스 보드에 더하자고 알린다.
- 책 표지: API에 표지가 없다. 회색 자리로 둔다.
- 실행 취소를 여럿 쌓기: 지금은 마지막 하나만. 불편하면 다시 본다.
- 지운 책의 사진이 업로드 큐에서 버려지는지: ②(`2026-11-09-ios-reading-session`)의 큐가 404를 어떻게 다루는지에 기댄다.
- 해보기 문구를 고칠 때 원래 제안으로 되돌리기: 서버에 `original_content`는 있지만 내보내지 않는다.
