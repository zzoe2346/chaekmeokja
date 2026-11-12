# Spec: 책 상세 독서 시작, 문장 상세 정리, 고치기 문구, 세션 배경

intent: [intent.md](intent.md) · previous: 2026-11-09-ios-actions-books, 2026-11-08-ios-my-sentences
depends: none
roadmap: none
linear: SEO-58
screens: 개선 캔버스 "책 상세 독서 시작, 문장 상세 정리"(https://claude.ai/artifact/4iTjVraa13YrpYAXH6DY5o) 보드 `Main.dc.html`(1-A 읽는 중), `BookFinished.dc.html`(1-A 다 읽은 책), `HlB.dc.html`(2-B 메뉴) (캔버스 버전 1794484328-9abb). 기존 보드 `v2-BookDetail`, `v2-HighlightDetail`, `v2-HighlightMenu`

## Design

서버와 API 계약은 바꾸지 않는다. 앱만 바꾼다.

### S15 독서 시작 버튼 (LIB-07)

- 책을 불러온 뒤(`phase == .loaded`) 화면 아래에 떠 있는 버튼 하나. 서재 `LibraryView.startReadingBar`와 같은 모양:
  - `Label(<문구>, systemImage: "book.fill")` + `.padding(.horizontal, DSSpacing.s2)`, `.dsGlass(prominent: true)`, `.dynamicTypeSize(...DynamicTypeSize.accessibility1)`.
  - 목록에 `.safeAreaInset(edge: .bottom)`로 붙이고 바깥 여백 `DSSpacing.s4`. 목록 마지막 줄이 버튼 위로 스크롤된다.
  - 실패 문구는 서재처럼 버튼 위 `.footnote` `DSColor.inkSecondary`.
- 문구: 상태가 `reading`이면 "이 책으로 독서 시작", `finished`면 "다시 읽기 시작".
- 누르면 `POST /sessions { bookId }`(책 고르기 없음).
  - 201 → `presentSession(.reading(sessionId:))` → S05.
  - 409 `SESSION_ALREADY_OPEN` + `details.sessionId` → 그 세션으로 S05. 문구 없음.
  - 404 → `phase = .notFound`("이 책을 찾을 수 없어요", 불러오기 404와 같음).
  - 연결 실패 → "인터넷에 연결되어 있지 않아요", 그 밖 → "잠시 뒤에 다시 해 주세요". 화면은 그대로.
  - 요청 중에는 버튼이 꺼지고 다시 눌러도 요청이 가지 않는다.
- 다 읽은 책으로 시작하면 서버가 책을 `reading`으로 돌린다(SES-01). 세션 화면이 닫혀 S15로 돌아오면 책을 다시 불러 상태 칩이 "읽는 중"이 된다.
- 다른 요청(고치기, 상태 바꾸기, 지우기)이 도는 중이면 버튼이 꺼진다. 시작 요청 중에는 메뉴가 꺼진다.

### S13 문장 카드와 메뉴 (MY-05)

- 문장 카드 섹션에는 문장(`sentenceStyle`)만 둔다. "직접 고치기"와 "AI로 고치기" 버튼을 지운다.
- 더 보기 메뉴: "문장 고치기"(`pencil`) → "쪽수 고치기"(`number`, 사진 있을 때) → "문장 지우기"(`trash`, `role: .destructive`). 책 상세 메뉴처럼 고치기가 위, 지우기가 맨 아래.
- `HighlightDetailModel.MenuItem`에 `.editText`를 더한다. `menuItems`: 사진 있음 `[.editText, .changePage, .delete]`, 없음 `[.editText, .delete]`. "문장 고치기"는 지금의 `startEdit()`를 부른다.
- 지울 것: `AIFixSheet.swift`, 모델의 `AIFixState`, `isAIFixSheetPresented`, `aiFixState`, `aiFixApplyError`, `isApplyingAIFix`, `isRequestingAIFix`, `aiFixChangeText`, `startAIFix`, `applyAIFix`, `cancelAIFix`, `closeAIFix`, `aiFixErrorMessage`, 뷰의 AI 시트. 앱 테스트 `AIFixTests.swift`, `AIFixFakes.swift`.
- 남길 것: `APIClient`의 `aiCorrection`과 `HighlightEditAPI` 프로토콜 요구(SEO-57). 앱 미리 보기 자리의 `aiCorrection` 구현은 프로토콜 때문에 남긴다.

### 고치기 문구 (MY-05, REV-10)

- 규칙: 고치는 동작은 "<대상> 고치기". "수정", "편집", "변경"은 화면 문구에 쓰지 않는다. `docs/design/design-system.md` "말투" 표 아래 한 줄.
- 바꿀 것:

| 자리 | 지금 | 바뀜 |
| --- | --- | --- |
| S13 고치기 시트 제목(`HighlightEditSheet`) | 직접 고치기 | 문장 고치기 |
| S08 직접 쓴 문장 시트 제목(`ReviewView`) | 직접 쓴 문장 고치기 | 문장 고치기 |
| S08 버리기 확인 제목 | 고친 글을 버릴까요? | 고친 내용을 버릴까요? |
| 버리기 버튼 4곳(`HighlightEditSheet`, `BookEditSheet`, `ActionEditSheet`, `ReviewView`) | 변경 사항 버리기 | 고친 내용 버리기 |

- 그대로: "제목과 저자 고치기", "쪽수 고치기", "문구 고치기", "계속 고치기", "탭해서 고치기", S08 새로 쓰기 제목 "직접 입력".

### 세션 배경과 전환 (SES-02, SES-03)

- `ReadingView`(S05), `ReviewView`(S08) 바깥에 `.frame(maxWidth: .infinity, maxHeight: .infinity).background(DSColor.bg)`. S10 `ActionSuggestView`, S11 `SummaryView`는 이미 `DSColor.bg`.
- `SessionFlowView`의 단계 전환을 `.transition(.push(from: .trailing))`에서 `.transition(.opacity)`로. 애니메이션 `.smooth`는 그대로.
- 시험 브랜치에서 사용자가 실기기로 보고 승인했다(intent).

### 문서

- `docs/common/screens.md`: S13 줄("문장 아래 … 버튼" → 메뉴의 문장 고치기, 쪽수 고치기, 지우기. `POST …/ai-correction` 지움), S15 줄(LIB-07 독서 시작, `POST /sessions`), 시안 표의 `v2-AIFix` 줄을 "(앱에서 지움, MY-05 이 폴더)"로, "S13 직접 고치기 시트" → "S13 문장 고치기 시트", S15 줄 흐름도에 `S15 -->|독서 시작| S05`.
- `docs/design/design-system.md` "말투": 고치기 규칙 한 줄.

### 시안과 다른 점

- 개선 캔버스는 비교용이다. 기존 보드와 다른 점:
  - `v2-BookDetail` → `Main.dc.html`·`BookFinished.dc.html`: 아래 떠 있는 버튼이 더해짐. 그 밖(머리, 독서 기록, 문장)은 같다.
  - `v2-HighlightDetail` → `HlB.dc.html`: 문장 카드 아래 두 버튼이 없음.
  - `v2-HighlightMenu` → `HlB.dc.html` 메뉴: 맨 위에 "문장 고치기"가 더해짐. 캔버스는 지우기 앞에 나눔 줄을 그렸지만 앱은 책 상세 메뉴(`v2-BookMenu`)처럼 나눔 줄 없이 둔다.
  - 캔버스의 버튼은 단색 강조색 캡슐로 그렸다. 앱은 서재와 같은 Liquid Glass(`dsGlass(prominent: true)`)다.

## Decisions

<!-- 읽음: docs/work/2026-11-09-ios-actions-books/intent.md (LIB-04~06 S15), docs/work/2026-11-08-ios-my-sentences/intent.md (MY-05), docs/work/2026-11-09-ios-reading-session/intent.md (SES-01~03, REV-10), docs/common/screens.md (S13·S15 줄, 시안 표), docs/design/design-system.md "말투", docs/dev/risk.md (위험 표), ios BookDetailModel·BookDetailView·LibraryView·LibraryModel·BookPickerModel·AppModel.presentSession·SessionFlowView·ReadingView·ReviewView·HighlightDetailModel·HighlightDetailView (지금 코드), ios/ChaekmeokjaTests AIFixTests·HighlightDetailTests·TabBarKeptTests (머지된 테스트, 소스 읽기 선례), 개선 캔버스 Main·BookFinished·HlB (시안) -->
- 네 가지 결정과 시안 고르기(1-A, 2-B)는 사용자가 채팅에서 정했다 (intent)
- 새 기능 ID LIB-07을 붙인다. LIB-04(책 상세 보기)에 넣지 않는다. 테스트 이름으로 새 동작을 따로 찾게 한다
- 409 열린 세션이면 책 고르기 시트처럼 그 세션을 연다. 같은 기기에서는 세션 화면이 떠 있어 S15에서 누를 수 없으니, 다른 기기에서 연 세션이 있을 때만 생긴다 (BookPickerModel과 같음)
- 시작 404는 불러오기 404와 같이 "이 책을 찾을 수 없어요" 화면으로 둔다. 지워진 책에서 시작을 다시 누르게 두지 않는다
- 시작 요청 중 두 번 눌러도 `POST /sessions`는 한 번. 서버도 열린 세션 하나로 막지만(409) 앱이 두 번 S05를 띄우지 않게 한다 (위험: 중복)
- 세션이 닫히면 S15가 책을 다시 부른다. `AppModel.presentedSession`이 nil로 바뀔 때(서재 `LibraryView`와 같은 방법). 화면 모델은 `sessionDidClose()`로 받는다
- `BookDetailModel`이 `sessionStartAPI`와 `presentSession`을 init으로 받는다. 기본값은 `NoSessionStartAPI()`와 빈 함수라 지금 테스트의 init 호출이 그대로 컴파일된다
- 문장 메뉴는 `MenuItem.editText`로 모델에 둔다. 뷰에만 고정 버튼을 두는 안은 버렸다. 메뉴 순서를 테스트로 판정할 수 있다
- AI 시트 테스트(`AIFixTests.swift`, `AIFixFakes.swift`)를 지운다. 기능을 지우므로 판정할 동작이 없다
- 앱 소스 문구·모양 대조는 `TabBarKeptTests`처럼 테스트가 `ios/Chaekmeokja`의 `.swift` 소스를 읽어 센다. 화면을 띄우지 않고 고정값으로 판정할 수 있다
- `APIClient`의 `aiCorrection`과 `docs/common/conventions.md`의 `AI_CORRECTION_UNAVAILABLE` 줄은 두고 SEO-57에서 서버와 함께 정리한다. 서버 API가 남아 있는 동안 계약 사본이 서버와 맞는다
- 메뉴 나눔 줄은 두지 않는다. 책 상세·해보기 상세 메뉴에 나눔 줄이 없다(통일)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AIFixTests.swift` 전부, `ios/ChaekmeokjaTests/AIFixFakes.swift` 전부 (새 동작: V9, 지움)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/HighlightDetailTests.swift` "MY-03 V17 photoId 있음 → …"의 `menuItems == [.changePage, .delete]`, `menuItems == [.delete]` 두 줄 (새 동작: V8)
- Dependencies: none

## Verify

- V1 (LIB-07) 읽는 중인 책을 불러옴 → `startReadingTitle == "이 책으로 독서 시작"`, `canStartReading == true` / 다 읽은 책 → `"다시 읽기 시작"`, `true`. 대조군: 불러오기 전(`.loading`), 불러오기 500(`.failed`), 404(`.notFound`) → `canStartReading == false`
- V2 (LIB-07) 읽는 중인 책 `bk_1`에서 `startReading()`, 201 `ses_new` → `startSession(bookId: "bk_1")` 1번, `presentSession(.reading(sessionId: "ses_new"))` 1번, `startReadingError == nil`
- V3 (LIB-07) 시작이 `SessionStartError.alreadyOpen(sessionId: "ses_open")` → `presentSession(.reading(sessionId: "ses_open"))` 1번, `startReadingError == nil`
- V4 (LIB-07) 응답 전에 `startReading()` 두 번 → `startSession` 1번, `presentSession` 1번, 요청 중 `canStartReading == false`. 대조군: 첫 번째 `APIError.network` 뒤 다시 → `startSession` 합 2번, 그 사이 `startReadingError == "인터넷에 연결되어 있지 않아요"`
- V5 (LIB-07) 시작 404 → `phase == .notFound`, `presentSession` 0번 / 500 → `startReadingError == "잠시 뒤에 다시 해 주세요"`, `phase == .loaded`, `presentSession` 0번
- V6 (LIB-07) 다 읽은 책에서 시작 201 → `sessionDidClose()`(서버는 이제 `reading`을 줌) → `bookDetail` 합 2번, `statusChipText == "읽는 중"`, `startReadingTitle == "이 책으로 독서 시작"`. 대조군: `sessionDidClose()` 전 → `statusChipText == "다 읽음"`, `bookDetail` 1번
- V7 (LIB-07) `toggleBookStatus()` 응답 전, 책 고치기 `saveEdit()` 응답 전, 책 지우기 `confirmDelete()` 응답 전 → 각각 `canStartReading == false` / 시작 요청 응답 전 → `isMenuEnabled == false`. 대조군: 각 요청이 끝난 뒤 → `canStartReading == true`, `isMenuEnabled == true`(지우기는 실패 응답으로 끝낸 뒤)
- V8 (MY-05) 사진 있는 문장 → `menuItems == [.editText, .changePage, .delete]` / 사진 없음 → `[.editText, .delete]`
- V9 (MY-05) 앱 소스(`ios/Chaekmeokja`의 `.swift`)에 `"AI로 고치기"` 0번, `AIFixSheet` 0번, `startAIFix` 0번. 대조군: 같은 셈이 `HighlightEditSheet(`을 1번 이상 찾음
- V10 (MY-05) `HighlightDetailView.swift`에 `Button("문장 고치기"` 1번, `"직접 고치기"` 0번 / `HighlightEditSheet.swift`에 `navigationTitle("문장 고치기")` 1번
- V11 (REV-10) `ReviewView.swift`에 `"직접 쓴 문장 고치기"` 0번, `"고친 글을 버릴까요?"` 0번, `"문장 고치기"` 1번 이상, `"고친 내용을 버릴까요?"` 1번. 대조군: `"직접 입력"` 1번 이상 (지금도 맞음: 대조군만)
- V12 (MY-05) 앱 소스 전체에 `"변경 사항 버리기"` 0번, `"고친 내용 버리기"` 4번, `"고친 내용을 버릴까요?"` 4번. 큰따옴표 안 문자열에 `수정`, `편집`, `변경` 0번. 대조군: 같은 셈이 `"쪽수 고치기"`를 1번 이상 찾음
- V13 (SES-03) `SessionFlowView.swift`에 `.transition(.opacity)` 1번, `.push(from: .trailing)` 0번
- V14 (SES-02) `ReadingView.swift`와 `ReviewView.swift`에 각각 `.background(DSColor.bg)`와 `.frame(maxWidth: .infinity, maxHeight: .infinity)`가 1번 이상. 대조군: `ActionSuggestView.swift`, `SummaryView.swift`에 `.background(DSColor.bg)` 1번 이상 (지금도 맞음: 대조군만)
- V15 (LIB-07) `BookDetailView.swift`에 `.dsGlass(prominent: true)`, `"book.fill"`, `.dynamicTypeSize(...DynamicTypeSize.accessibility1)`, `.safeAreaInset(edge: .bottom)`이 각각 1번. 대조군: `LibraryView.swift`의 독서 시작 버튼에 같은 셋이 있음 (지금도 맞음: 대조군만)
- V16 (LIB-07) `BookDetailView.swift`에 `presentedSession`과 `sessionDidClose()`가 각각 1번 이상. 대조군: `LibraryView.swift`에 `presentedSession == nil` 변화 처리가 있음 (지금도 맞음: 대조군만)
- V17 (MY-05) `docs/design/design-system.md` "말투" 절(다음 `## `까지)에 `고치기`와 `수정`이 든 줄이 1번 이상 / `docs/common/screens.md`에 `ai-correction` 0번, `S15 -->|독서 시작| S05` 1번. 대조군: `screens.md`에 `S03[S03 서재] -->|독서 시작| S05` 1번 (지금도 맞음: 대조군만)

## Deferred

- 서버 AI 교정 API, 정책 값 P-MY-02·03, `AI_CORRECTION_USAGE`, 앱 `APIClient.aiCorrection`, `conventions.md`의 ai-correction 줄: Linear SEO-57
- 기존 `v2-BookDetail`·`v2-HighlightDetail`·`v2-HighlightMenu` 보드를 개선 캔버스대로 고치기: 시안 정리 때(`docs/design/README.md` "바꿀 때")
- 화면 모양(떠 있는 버튼이 마지막 줄을 가리지 않음, 크로스페이드, 라이트·다크·큰 글자)은 자동 테스트로 보지 않는다. 시뮬레이터와 실기기 QA로 본다
