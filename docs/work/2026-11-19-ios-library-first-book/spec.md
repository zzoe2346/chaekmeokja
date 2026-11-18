# Spec: 읽는 책이 없는 서재에 첫 책 카드

intent: [intent.md](intent.md) · previous: [2026-11-10-ios-library-refresh](../2026-11-10-ios-library-refresh/spec.md), [2026-11-08-ios-start-library](../2026-11-08-ios-start-library/spec.md)
depends: none
roadmap: none
linear: SEO-111
screens: 빈 서재 D안 시안 https://claude.ai/artifact/QcQ1YqmH7cWNdYkcjeQzF8 (버전 1795010485-4aa8). 카드 안 버튼과 아래 안내 칸은 빼고 떠 있는 버튼이 시작을 맡는다(B안, 기기 시제품 `claude/empty-library-first-book` d99e6db)

## Design

API 계약과 서버는 바꾸지 않는다. 앱만 고친다. 이미 있는 `POST /books`(LIB-03)와 `POST /sessions`(SES-01)를 `BookAddModel` 그대로 쓴다.

### 언제 보이나

- `LibraryModel.showsFirstBookCard` = `phase == .loaded && readingBookTotal == 0`. 다 읽은 책 수와 상관없다.
- 칸 순서와 `LibrarySection`은 그대로다. `.emptyLibrary` 칸이 예전 빈 화면 대신 첫 책 카드를 그린다. 오늘의 문장·다 읽은 책 칸은 있으면 지금처럼 위·아래에 그린다.

### 카드 (`FirstBookSection`, LibraryView 안)

- 흰 카드 한 칸(목록 기본 행 배경). 위에서부터:
  1. 표지 자리 3칸(56×82, 모서리 `DSRadius.sm`, 점선 1.5). 가운데는 `DSColor.brand` 점선과 `plus`. VoiceOver에서 숨김
  2. 제목(`.title3` bold, 머리 특성), 설명(`.subheadline`, `DSColor.inkSecondary`), 가운데 정렬
  3. 제목 칸: `TextField("책 제목")`, `DSColor.surfaceSunken` 면, 모서리 `DSRadius.md`, 높이 44 이상, `.autocorrectionDisabled()`, `.submitLabel(.go)`
  4. 제목 칸 아래 안내(`DSColor.warning`, footnote): `BookAddModel.message` 그대로. 같은 책이고 그 책 ID를 알면 "그 책으로 독서 시작" 링크(LIB-03과 같음)
- 두 상태(`LibraryModel.firstBookCard`):

| 상태 | `kind` | 제목 | 설명 | 표지 자리 왼쪽 칸 |
| --- | --- | --- | --- | --- |
| 다 읽은 책 0권 | `.first` | 첫 책을 골라 볼까요? | 지금 읽는 책 제목을 적으면 바로 독서를 시작해요 | 빈 점선 |
| 다 읽은 책 1권 이상 | `.next` | 다음 책을 골라 볼까요? | 다음에 읽을 책 제목을 적으면 바로 독서를 시작해요 | `DSColor.surfaceSunken` 면과 `checkmark`(점선 없음) |

- 저자 칸은 없다. `author`는 보내지 않는다.

### 떠 있는 버튼

- 같은 `dsGlass(prominent: true)` 버튼, `book.fill`. 모델이 이름과 켜짐을 정한다:
  - `startButtonTitle`: 카드가 보이면 "추가하고 독서 시작", 아니면 "독서 시작"
  - `canTapStartButton`: 카드가 보이면 `!isOffline && firstBook.canAdd`, 아니면 지금의 `canStartReading`
  - `tapStartButton()`: 카드가 보이면 `firstBook.add()`, 아니면 지금의 `startReading()`
- `startReading()`은 그대로 둔다(책이 없으면 책 추가 시트, 있으면 책 고르기 시트). 화면에서 카드가 보이는 동안에는 부르지 않는다.
- 버튼 위 안내(`startReadingHint`)는 지금 그대로: 세션 시작 실패 문구, 연결 없음이면 "연결되면 독서를 시작할 수 있어요".

### 첫 책 입력 모델

- `LibraryModel.firstBook: BookAddModel`(모드 `.addAndStart`), 책 추가 시트와 같은 인자(`bookTitleMaxLength`, `onAdded`, `onOpenBook`, `onStarted`, `onStartFailed`).
- `onAdded`(201) 뒤 `firstBook`을 새로 만들어 칸을 비우고 `GET /library`를 다시 부른다(지금 `bookAdded()`). 읽는 책이 1권이 되어 카드가 사라진다.
- 키보드의 이동 키(`onSubmit`)도 `tapStartButton()`과 같다.

### 키보드

- 목록에 `.scrollDismissesKeyboard(.immediately)`.
- 카드 행에 `contentShape` + `onTapGesture`로 제목 칸 포커스를 푼다. 제목 칸을 누르는 것은 칸이 먼저 받는다.

### 지우는 것

- 예전 빈 화면(`ContentUnavailableView` "아직 읽는 책이 없어요")
- 시제품의 `-PrototypeEmptyLibrary` 실행 인자, `previewsFirstBook`, `Persisted…` 기본값 키. 시제품 브랜치는 머지하지 않고 이 spec으로 새로 만든다

### 문서 같이 고치기

- `docs/common/screens.md` S03: "읽는 책이 없을 때" 줄을 첫 책 카드로(보드는 위 `screens:`), 화면 이동 그림에 `S03 -->|첫 책 카드에서 추가하고 독서 시작| SES`
- `docs/design/design-system.md` 90줄 "서재 독서 시작": 첫 책 카드가 보이는 동안 이름이 "추가하고 독서 시작"

## Decisions

- 시작 버튼은 카드 안이 아니라 떠 있는 버튼이 맡는다. 사람이 기기 시제품을 보고 정함(2026-11-19, B안). 버린 것: 카드 안 초록 버튼(디자인 시스템 "본문 주요 버튼은 검정 캡슐"과 어긋남), 카드 안 검정 버튼(버튼이 둘)
- 다 읽은 책만 있어도 같은 카드, 문구와 그림만 바꾼다. 사람이 정함(2026-11-19)
- 카드 아래 "책을 읽고 나면 여기에" 칸은 넣지 않는다. 사람이 정함(2026-11-19)
- 저자 칸 없음. 사람이 정함(2026-11-19)
- 서재 빈 상태를 카드 배경 없이 두던 QA13-10 결정을 이 화면에서는 바꾼다 (제목 칸이 들어가는 입력 묶음이라 흰 카드가 묶어 준다. 내 문장·해보기 빈 상태는 그대로)
- 추가와 세션 시작은 `BookAddModel`을 그대로 쓴다 (두 번 누름 막기, 길이 검사, 409·422·연결 실패 문구가 LIB-03·SES-01에서 이미 검사됨) (위험: 중복, 묻지 않음)
- `startReading()`은 바꾸지 않고 `tapStartButton()`을 새로 둔다 (머지된 LIB-03 V28, 책 고르기 테스트가 `startReading()`의 지금 동작을 판정한다)
- `LibrarySection`에 새 칸을 더하지 않는다 (머지된 IOS-19 V2가 빈 서재의 칸 목록을 판정한다. 그리는 것만 바뀐다)
- 연결 없음(캐시로 보임)에서는 카드는 보이고 버튼은 꺼진다 (지금 "독서 시작"과 같은 규칙, 안내도 같은 문구)
- 다 읽은 책을 다시 읽는 길은 책 상세(S15) "다시 읽기 시작"이 맡는다 (intent Out of scope. 지금은 책 고르기 시트에서도 됐지만 카드가 보이는 동안 그 시트를 열지 않는다)
- 표지 자리 왼쪽 칸 체크 표시는 장식이라 VoiceOver에서 숨긴다. 다 읽은 책 수는 아래 "다 읽은 책 N권" 칸이 읽어 준다
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/EmptyAndLargeTextTests.swift` "MY-01 V14 소스: 세 빈 상태(…)" (서재 빈 상태 식과 "아직 읽는 책이 없어요" 1번을 판정. 새 동작: V9. 내 문장·해보기 판정은 남긴다)
- Dependencies: none

<!-- 읽음: docs/work/2026-11-08-ios-start-library/{intent,spec}.md (LIB-01 빈 서재 V22, LIB-03 V28~V33) -->
<!-- 읽음: docs/work/2026-11-10-ios-library-refresh/{intent,spec,report}.md (칸 순서, IOS-19 V2) -->
<!-- 읽음: docs/common/screens.md (S03·S04, 시안 표) -->
<!-- 읽음: docs/design/design-system.md 90줄 (서재 독서 시작 버튼) -->
<!-- 읽음: docs/dev/risk.md (중복) -->
<!-- 읽음: ios/Chaekmeokja/Features/Library/{LibraryModel,LibraryView,BookAddModel}.swift, BookPicker/BookPickerModel.swift (지금 동작) -->
<!-- 읽음: ios/ChaekmeokjaTests/EmptyAndLargeTextTests.swift (고칠 머지된 테스트 찾기) -->

## Verify

- 언제 보이나 (LIB-08)
  - V1 (LIB-08) `readingBookTotal` 0, `finishedBookCount` 0 → `showsFirstBookCard` true, `firstBookCard.kind` `.first`, 제목 "첫 책을 골라 볼까요?", 설명 "지금 읽는 책 제목을 적으면 바로 독서를 시작해요" / `finishedBookCount` 2 → `.next`, "다음 책을 골라 볼까요?", "다음에 읽을 책 제목을 적으면 바로 독서를 시작해요". 대조군: `readingBookTotal` 1 → `showsFirstBookCard` false
  - V2 (LIB-08) 불러오는 중(`.loading`), 불러오지 못함(`.failed`) → `showsFirstBookCard` false. 대조군: 연결 실패 + 캐시(`readingBookTotal` 0) → true
  - V3 (LIB-08) `readingBookTotal` 0, `finishedBookCount` 2, `todayReview` 있음 → `sections` = [오늘의 문장, 빈 서재, 다 읽은 책] (지금도 맞음: 칸 목록은 바꾸지 않음)
- 떠 있는 버튼 (LIB-08)
  - V4 (LIB-08) 카드가 보임, 제목 "" → `startButtonTitle` "추가하고 독서 시작", `canTapStartButton` false / 제목 "  " → false / 제목 "[책 제목]" → true. 대조군: `readingBookTotal` 1 → "독서 시작", `canTapStartButton` == `canStartReading`
  - V5 (LIB-08) 카드가 보임, 제목 "  [책 제목]  " → `tapStartButton()` → `POST /books` 1번, 본문 `title` "[책 제목]", `author` 키 없음, 201 뒤 `POST /sessions` 1번(그 책 ID), `presentSession(.reading(sessionId:))` 1번, `GET /library` 1번 더. 대조군: 책 고르기 시트·책 추가 시트 모두 뜨지 않음(`isBookPickerPresented`, `isBookAddPresented` false) / `finishedBookCount` 2(`.next`), 제목 "[책 제목]" → 같은 결과, 책 고르기 시트 안 뜸, `sections`에 다 읽은 책 칸 그대로
  - V6 (LIB-08, 위험: 중복) 카드가 보임, 응답 전에 `tapStartButton()` 두 번 → `POST /books` 1번, `POST /sessions` 1번. 대조군: 첫 응답 연결 실패 뒤 다시 → `POST /books` 합 2번, 그 사이 `firstBook.message` "인터넷에 연결되어 있지 않아요"
  - V7 (LIB-08) 카드가 보임, `POST /books` 409 `BOOK_DUPLICATE`(`details.bookId` bk_9) → `firstBook.message` "이미 서재에 있는 책이에요", `canTapStartButton` false, "그 책으로 독서 시작" 보임 → 누름 → `POST /sessions` bk_9로 1번 / 422 `VALIDATION_FAILED`, `message` "제목이 너무 길어요" → `firstBook.message` "제목이 너무 길어요", `POST /sessions` 0번 / 201 뒤 `POST /sessions` 연결 실패 → `startReadingHint` "인터넷에 연결되어 있지 않아요", `GET /library` 1번 더
  - V8 (LIB-08) `bookTitleMaxLength` 5 → 제목 5자 `canTapStartButton` true / 6자 false. 대조군: 연결 실패 + 캐시로 카드가 보임, 제목 "[책 제목]" → false, `startReadingHint` "연결되면 독서를 시작할 수 있어요"
  - V10 (LIB-08) 카드가 보이는 동안 `startReading()`을 직접 부름 → 지금처럼 책 추가 시트(`finishedBookCount` 0) / 책 고르기 시트(`finishedBookCount` 1) (지금도 맞음: LIB-03 V28과 책 고르기 테스트 그대로)
  - V11 (LIB-08) 201 뒤 → `firstBook.title` "" (새 입력 모델). 대조군: 409 뒤 → 제목 그대로
- 소스 검사 (LIB-08)
  - V9 (LIB-08) 소스: `"아직 읽는 책이 없어요"` 앱 전체 0번, `LibraryView.swift`에 `"추가하고 독서 시작"` 0번(이름은 모델에서), `LibraryModel.swift`에 1번. 대조군: 내 문장·해보기 빈 상태의 MY-01 V14 판정(카드 배경 0번, `dsSecondary` "서재로 가기" 1번, 문구 각 1번)은 그대로 통과
  - V12 (LIB-08) 소스: `git grep -n "PrototypeEmptyLibrary\|previewsFirstBook" -- ios` → 0줄. 대조군: `git grep -n "scrollDismissesKeyboard" -- ios/Chaekmeokja/Features/Library` → 1줄
  - V13 (LIB-08) 소스: `FirstBookSection`에 `TextField` 1번, `"저자"` 0번, `.autocorrectionDisabled()` 1번, `Button(` 은 "그 책으로 독서 시작" 하나뿐, `.onSubmit` 1번이고 그 안에서 `tapStartButton()`을 부름. 대조군: 제목 "" → `tapStartButton()` 뒤 `POST /books` 0번
  - V14 (LIB-08) 소스: 카드 행에 `.contentShape`와 `.onTapGesture` 각 1번, 그 안에서 제목 칸 포커스를 `false`로 둠. 대조군: 제목 `TextField` 식에는 `onTapGesture` 0번. `FirstBookSection`에 `dsGlass`·`book.fill` 0번(떠 있는 버튼 개수 판정 LIB-07 V15, IOS-27 V16이 그대로 통과)
  - V15 (LIB-08) 문서: `git grep -n "추가하고 독서 시작" -- docs/common/screens.md docs/design/design-system.md` → 각 1줄 이상. 대조군: `screens.md`에 "아직 읽는 책이 없어요" 0줄
- 기기에서 볼 것 (테스트 아님, `/ship` 보고에 적음)
  - 라이트, 다크, 대비 증가, 가장 큰 글자에서 카드가 잘리지 않는지. 키보드가 올라오면 떠 있는 버튼이 키보드 위에 붙는지
  - 카드 안 제목 칸 밖을 누르면, 목록을 끌면 키보드가 내려가는지. 회색 빈 곳은 내려가지 않아도 됨
  - VoiceOver가 표지 자리를 건너뛰고 제목을 머리로 읽는지

## Deferred

- 카드 사이 회색 빈 곳을 눌러 키보드 내리기 (목록 바탕은 누르기를 받지 않음. 기기에서 불편하면 다음 일)
- `v2-LibraryEmpty` 보드를 "작업 중" 캔버스에 첫 책 카드 보드로 새로 그리기 (사람이 캔버스를 정리할 때)
