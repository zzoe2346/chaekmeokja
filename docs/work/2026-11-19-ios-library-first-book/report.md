# Report: 읽는 책이 없는 서재에 첫 책 카드

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 추가와 세션 시작은 `BookAddModel`을 그대로 써서 두 번 누름을 막는다 (spec Decisions, 위험: 중복, 묻지 않음)

## Assumptions

- slice: 키보드 동작(V12, V14)과 화면 문서(V15)를 카드 단위와 나눠 둘째 단위로 둠 (뷰 수식어와 문서라 화면 모델 리뷰와 따로 보는 편이 쉬움)
- slice: 첫 책 카드 문구를 담는 이름을 `LibraryModel.firstBookCard`(`FirstBookCard`, `kind`·`title`·`message`)로 정함 (V1이 뷰 없이 문구를 확인하려면 모델 이름이 필요. 오늘의 문장 `todayCard`와 같은 방식)

## Changes

- first-book-card: V13 테스트가 `tapStartButton()` 안의 "Button("까지 세어 어떤 구현도 통과할 수 없었음. 구현 전에 테스트를 쓴 에이전트가 앞에 식별자 글자가 붙지 않은 것만 세게 고쳐 테스트 커밋에 합침(판정 뜻은 그대로, 푸시 전)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 201 뒤 서재를 다시 받기 전 카드가 남은 틈에 다른 제목으로 다시 누르면 책 두 권이 들어감 (중복) | Medium | fixed | 책이 하나 더 생겨 데이터가 어긋남. `tapStartButton()`이 `firstBook.add()`가 끝날 때까지(세션 시작 포함) 버튼을 끔 | first-book-card |
| 409 뒤 "그 책으로 독서 시작" 두 번 누르기 | Low | kept | `BookAddModel.start`의 `isStarting`이 이미 막음. 테스트만 없음 | first-book-card |
| 201 뒤 `GET /library`가 연결 실패면 카드가 빈 제목 칸으로 남음 | Low | kept | 책 추가 시트의 `bookAdded()`와 같은 동작. 다시 넣으면 409 같은 책 안내가 뜸 | first-book-card |
| `.loading`·`.failed`에서 읽는 책 칸이 빔 | Low | kept | 칸 목록은 `phase == .loaded`일 때만 그림. 해당 없음 | first-book-card |

## Not tested

- first-book-card: V3, V10은 spec에 "지금도 맞음"으로 적힌 줄. 이 층에서는 새 이름(`showsFirstBookCard` 등)이 없어 컴파일 실패로만 실패함
- first-book-card: 뷰 연결(`FirstBookSection`이 `firstBook`에 묶이는지, 떠 있는 버튼이 `startButtonTitle`·`canTapStartButton`·`tapStartButton()`을 쓰는지)은 모델 테스트로 확인하지 않음. 기기에서 볼 것
- first-book-card: 201 뒤 `GET /library` 실패 경로, `tapStartButton()`이 `startFailure`를 지우는지, 201 뒤 틈의 두 번째 누르기
