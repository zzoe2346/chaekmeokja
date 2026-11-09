# Plan: 해보기 목록·상세와 책 상세 화면

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- ①이 `AppModel`, `MainTabView`(해보기 탭은 `ComingSoonView`), `LibraryView`·`LibraryModel`(`path: [HighlightRoute]`), `BookAddModel`, `RelativeDay`, 패키지 `BooksAPI.books`·`BookAddAPI.addBook`(409는 `APIError`)을 남겼다.
- ④(#199~#208)가 `HighlightDetailView(id:onSelectAction:)`, `MySentencesView(bookId:)`, `HighlightRoute`를 남겼다. 생성 클라이언트에 `actionList/Detail/Change/Delete/Restore`, `bookDetailGet/Change`, `bookDelete`가 이미 있다. 진행 중인 관련 PR 없음.

## Shape
- 패키지 `APIClient/Features/`: `ActionsAPI`(list, detail, update, delete, restore)와 모델(`Action`, `ActionPage`, `ActionCounts`, `ActionSource`, `ActionStatus`), `BookDetailAPI`(detail, update, delete)와 `BookDetail`(`sessions`, `sessionTotal`, `highlightCount`, `actionCount`), `BookAddError.duplicate(existingBookId:)`
- 앱: `Features/Actions`(`ActionListModel(bookId:)`, `UndoBanner`), `Features/ActionDetail`(`ActionDetailModel(id:)`), `Features/BookDetail`(`BookDetailModel(id:)`, `BookEditSheet`)
- 경로: 탭 스택의 값을 `AppRoute`(`.book(id)`, `.action(id)`, `.highlight(id)`)로 바꾼다. `AppConfig`에 `actionContentMaxLength`
- 시계(실행 취소 띠 4초·2초, 날짜)와 시간대는 주입해 테스트에서 고정한다

## Verify
- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`xcodebuild test … -testPlan Chaekmeokja`)
- 단위별: 같은 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>` 또는 `-only-testing:APIClientTests/<스위트>`

## Units

### 1. 해보기 탭에서 해볼 것·해본 것을 보고 체크한다
- Branch: action-list
- Depends on: none
- Done when: MY-06
- Tests: V1, V2, V3, V4, V4b, V5, V5b, V6, V7, V8
- Touches: 앱 Features(Actions, MainTabs), APIClient Features(ActionsAPI list·update)
- Risk: 중복
- Size: M

### 2. 해보기를 밀어서 지우고 실행 취소로 되살린다
- Branch: action-delete-undo
- Depends on: 1
- Done when: MY-09(목록에서 지우기, 실행 취소)
- Tests: V9, V9b, V10, V10b, V11, V12, V13, V13b
- Touches: 앱 Features(Actions), APIClient Features(ActionsAPI delete·restore)
- Risk: none
- Size: M

### 3. 해보기 상세에서 문구를 고치고 상태를 바꾸고 출처 문장으로 오간다
- Branch: action-detail
- Depends on: 2
- Done when: MY-07, MY-08, MY-09(상세의 삭제)
- Tests: V14, V14b, V15, V16, V17, V17b, V18, V19, V19b, V33, V34
- Touches: 앱 Features(ActionDetail, Actions, HighlightDetail 해보기 줄, MySentences·Library 경로), App(AppConfigStore), APIClient Features(ActionsAPI detail, AppConfigAPI `actionContentMaxLength`)
- Risk: 데이터노출, 중복
- Size: M

### 4. 서재의 책을 눌러 책 상세에서 기록·문장·해보기를 본다
- Branch: book-detail
- Depends on: 3
- Done when: LIB-01, LIB-04
- Tests: V20, V21, V22, V22b, V23, V24, V25, V30, V31
- Touches: 앱 Features(BookDetail, Library 경로, Actions `bookId`), APIClient Features(BookDetailAPI detail)
- Risk: none
- Size: M

### 5. 책 상세에서 책을 고치고, 상태를 바꾸고, 지운다
- Branch: book-edit-delete
- Depends on: 4
- Done when: LIB-05, LIB-06
- Tests: V26, V26b, V27, V28, V28b, V29
- Touches: 앱 Features(BookDetail, Library 다시 불러오기), APIClient Features(BookDetailAPI update·delete)
- Risk: 데이터정합, 중복
- Size: M

### 6. 같은 책 안내의 "책 보기"로 그 책 상세에 간다
- Branch: book-add-duplicate-link
- Depends on: 5
- Done when: LIB-03
- Tests: V32
- Touches: 앱 Features(Library 책 추가), APIClient Features(BookAddAPI 409 `details.bookId`)
- Risk: none
- Size: S

## App-only
- 밀어서 지우기 손짓, 실행 취소 띠가 탭 바 위에 뜨는 모양, 라이트·다크·대비 증가·큰 글자에서 시안처럼 보이는지

## Rejected
- 패키지 API만 먼저 한 단위로: 혼자 테스트할 사용자 동작이 없다
- 상세의 삭제(V19)를 단위 2에: 상세 화면이 단위 3에서 처음 생긴다
- "책 보기"(V32)를 단위 4에: 단위 4가 V 9개로 크다. 이 링크는 책 상세만 있으면 따로 확인된다

## Deferred
- spec Deferred 그대로(시안의 "책 보기", 책 표지, 실행 취소 쌓기, 지운 책 사진의 업로드 큐, 원래 제안으로 되돌리기)
