# Plan: 읽는 책이 없는 서재에 첫 책 카드

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- 서재 빈 상태는 `LibraryView.readingSection`의 `ContentUnavailableView`("아직 읽는 책이 없어요"). 떠 있는 "독서 시작"은 `LibraryModel.startReading()`(책 0권이면 책 추가 시트 `.addAndStart`, 아니면 책 고르기). 책 추가와 시작은 `BookAddModel`이 맡는다.
- 진행 중: #440(data-change-events)이 `LibraryModel`·`LibraryView`의 다른 곳(불러오기 취소, `onDataChange`)을 고친다. 겹치는 줄 없음, 먼저 머지되면 `gh stack rebase`.
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/EmptyAndLargeTextTests.swift` "MY-01 V14" (폴더 없는 PR, /build가 연다)

## Shape

- `LibraryModel`
  - `firstBook: BookAddModel` (모드 `.addAndStart`, 책 추가 시트와 같은 콜백. 201 뒤 새로 만듦)
  - `showsFirstBookCard: Bool` (`phase == .loaded && readingBookTotal == 0`)
  - `firstBookCard: FirstBookCard?` — `struct FirstBookCard { kind: Kind; title: String; message: String }`, `enum Kind { case first, next }`
  - `startButtonTitle: String`, `canTapStartButton: Bool`, `tapStartButton()`
  - `startReading()`, `LibrarySection`은 그대로
- `LibraryView`: `FirstBookSection`(카드), 떠 있는 버튼이 위 세 이름을 씀, 목록 `.scrollDismissesKeyboard(.immediately)`

## Verify

- 단위별: `xcodebuild test … -only-testing:ChaekmeokjaTests/<그 단위 스위트>` (`ios/CLAUDE.md` 명령 절, `-derivedDataPath build/DerivedData`)
- 전체: `ios/CLAUDE.md` 포맷 검사와 테스트 명령

## Units

### 1. 책이 없는 서재에서 카드의 제목으로 바로 시작
- Branch: first-book-card
- Depends on: none
- Done when: LIB-08 (책 0권 카드, 다 읽은 책만 있을 때 카드, 버튼 하나로 시작, 책이 생기면 원래대로)
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V13
- Touches: iOS 앱 Features/Library (화면 모델, 뷰)
- Risk: 중복
- Size: M

### 2. 키보드 내리기와 화면 문서
- Branch: first-book-keyboard
- Depends on: 1
- Done when: LIB-08 (제목을 적다가 키보드를 내린다)
- Tests: V12, V14, V15
- Touches: iOS 앱 Features/Library (뷰), docs/common/screens.md, docs/design/design-system.md
- Risk: none
- Size: S

## App-only

- 라이트·다크·대비 증가·가장 큰 글자에서 카드 모양, 키보드 위에 붙는 떠 있는 버튼, VoiceOver가 표지 자리를 건너뛰는지 (spec "기기에서 볼 것")

## Rejected

- 단위 하나로 묶기: 키보드 동작은 화면 모델과 상관없는 뷰 수식어라 따로 보는 편이 리뷰가 쉽다
- 카드를 `LibrarySection`의 새 칸으로: 머지된 IOS-19 V2가 칸 목록을 판정한다(spec Decisions)

## Deferred

- 카드 사이 회색 빈 곳을 눌러 키보드 내리기 (spec Deferred)
- `v2-LibraryEmpty` 보드를 첫 책 카드 보드로 다시 그리기 (spec Deferred)
