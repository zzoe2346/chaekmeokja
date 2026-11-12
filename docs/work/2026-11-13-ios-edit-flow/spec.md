# Spec: 고치기·지우기 흐름 통일과 버그 2개

intent: [intent.md](intent.md) · previous: 2026-11-12-ios-detail-tidy, 2026-11-09-ios-actions-books, 2026-11-09-ios-reading-session
depends: none
roadmap: none
linear: SEO-59
screens: none (새 시안 없음. 보고서 캔버스 https://claude.ai/artifact/U8xqDBtPdFcEyLTVn9XFKp 보드 `Bugs.dc.html`, `EditSheets.dc.html`, 캔버스 버전 1794504341-5a51. 기존 보드 `v2-ActionDetail`, `v2-HighlightEdit`, `v2-HighlightMenu`, `v2-BookMenu`, `v2-MyActionsUndo`)

## Design

서버와 API 계약은 바꾸지 않는다. 앱만 바꾼다.

### 고치기 시트 틀 (MY-05, LIB-05, MY-08)

세 시트(`HighlightEditSheet`, `BookEditSheet`, 새 `ActionDetailEditSheet`)가 아래를 따른다.

- `NavigationStack` + `Form`, 제목 inline. 툴바 `.cancellationAction` "취소", `.confirmationAction` `Button("저장", role: .confirm)`. 아래 고정 버튼은 두지 않는다(`BookEditSheet`의 `safeAreaInset` dsPrimary "저장"을 지운다).
- 저장 켜짐: 앞뒤 공백을 지운 값이 1자 이상, 상한 이하, **처음 값과 다름**, 요청 중이 아님. 책은 제목 또는 저자 중 하나라도 다를 때.
- 상한이 있으면 칸 아래(섹션 footer) 오른쪽에 `"<글자 수> / <최대>"`. 글자 수는 앞뒤 공백을 지운 `Character` 수(서버와 같은 셈). 상한을 받지 못했으면(nil) 보이지 않는다. 상한을 넘으면 그 숫자를 `DSColor.warning`으로.
- 오류 문구는 칸 아래 footer, `.font(.footnote)`, `DSColor.warning`.
- 저장 요청 중에는 "취소"가 꺼지고 `interactiveDismissDisabled(isDirty || 요청 중)`.
- 바뀐 게 있으면 "취소"·끌어 닫기 → `confirmationDialog("고친 내용을 버릴까요?")` "고친 내용 버리기"(destructive) / "계속 고치기". 지금 문장·책 시트와 같다.
- 모델 쪽 새 값:
  - `HighlightDetailModel.editCounterText: String?`, `isSavingEdit`를 `private(set)`로 연다.
  - `BookDetailModel.editTitleCounterText: String?`, `editAuthorCounterText: String?`, `canSaveEdit`에 "처음 값과 다름"을 더한다. 처음 값은 `startEditing()` 때의 `book.title`, `book.author ?? ""`.
  - `ActionDetailModel.editCounterText: String?`, `canSaveEdit`에 `trimmed != content`를 더한다.

### S18 해보기 고치기 (MY-08)

- 카드에서 "탭해서 고치기" 글, 카드 탭 제스처(`onTapGesture` → `startEditing()`), `accessibilityHint("탭해서 고치기")`, 카드 안 입력칸과 "취소/저장" HStack을 지운다. 카드는 늘 문구만 보인다.
- 더 보기 메뉴: `Menu("더 보기", systemImage: "ellipsis")` 안에 `Button("해보기 고치기", systemImage: "pencil")` → `Button("해보기 지우기", systemImage: "trash", role: .destructive)`. 고치기는 `startEditing()`.
- 새 `ActionDetail/ActionDetailEditSheet.swift`: 제목 "해보기 고치기", `TextField("해볼 것", axis: .vertical).lineLimit(3...8)`, 위 틀대로. `.sheet(isPresented:)`는 `model.isEditing`에 묶는다(닫히면 `cancelEditing()`).
- 모델의 `startEditing()`, `cancelEditing()`, `saveEdit()`, `editText`, `editError`, `isEditing`, `isSaving`은 이름과 동작을 그대로 둔다. `isEditing`이 이제 "시트가 열림"을 뜻한다.
- 메뉴는 요청 중(`isChangingStatus`, `isDeleting`, `isSaving`)에 꺼진다(`isMenuEnabled`). 지금 지우기 항목만 끄던 `.disabled(!isDeleteEnabled)`는 메뉴 전체로 옮긴다.
- 확인 알림 "이 해보기를 지울까요?"와 아래 상태 버튼은 그대로.

### S08 원본 보기 쪽수 오류 (CAP-06)

- `ReviewModel`에 `private(set) var pageSaveError: String?`. `changePageNumber(photoId:text:)`가 시작할 때 nil, 성공하면 nil, 연결 실패면 "인터넷에 연결되어 있지 않아요", 그 밖이면 "잠시 뒤에 다시 해 주세요". 이 함수는 더 이상 `message`를 바꾸지 않는다.
- 원본 보기의 `pageBar`가 `pageSaveError`를 쪽수 칸 위에 `.footnote`, `DSColor.warning`(사진 위 유리라 다크 값이 보이게 `.environment(\.colorScheme, .dark)` 안)로 보인다. 시트를 열 때(`onAppear`) nil로 지운다(`clearPageSaveError()`).

### S13 쪽수 고치기 규칙 (MY-05)

- `HighlightDetailModel.canSavePage: Bool`: 요청 중이 아니고, `ReviewModel.isValidPageNumber(pageText)`(빈 글 또는 1~9999)이며, 앞뒤 공백을 지운 `pageText`가 지금 쪽수 글(`detail.page.map(String.init) ?? ""`)과 다를 때.
- 알림 "저장"에 `.disabled(!model.canSavePage)`. `savePage()`는 `canSavePage`가 아니면 아무것도 하지 않는다. "쪽수는 숫자로 적어 주세요" 오류 알림 경로는 지운다(저장이 꺼져 닿지 않음).
- 서버 오류 알림(422 message, 409 "지금은 쪽수를 고칠 수 없어요")은 그대로.

### 책 추가 버리기 확인 (LIB-03)

- `BookAddModel.isDirty: Bool`: 제목이나 저자에 공백 아닌 글자가 있을 때.
- `BookAddView`의 "닫기"가 `isDirty`면 `confirmationDialog("적은 내용을 버릴까요?")` "적은 내용 버리기"(destructive) / "계속 쓰기". 아니면 바로 닫는다. `interactiveDismissDisabled(model.isDirty)`.
- "추가" 버튼 자리와 모양은 그대로(새로 만드는 시트라 고치기 틀 밖).

### 더 보기 메뉴 (MY-05, MY-08, LIB-04)

- 세 상세의 메뉴 라벨을 `Menu("더 보기", systemImage: "ellipsis") { … }` 한 꼴로. `HighlightDetailView`의 `label: { Image(…).accessibilityLabel(…) }`와 `BookDetailView`의 `label: { Label(…) }`을 바꾼다.
- `HighlightDetailModel.isMenuEnabled`: `!isSavingEdit && !isSavingPage && !isDeleting`. 메뉴에 `.disabled(!model.isMenuEnabled)`. 책은 이미 있다.

### 오류 글자 색

- `Chaekmeokja/Features`의 `.foregroundStyle(.red)` 4곳(`HighlightEditSheet`, `ActionDetailView` 2곳, `MySentencesView`)을 `DSColor.warning`으로. `ReviewView` 직접 쓴 문장 시트의 `Button("이 문장 지우기", role: .destructive)`에서 `.tint(.red)`를 지운다(role이 이미 빨강).

### 실행 취소 띠 (MY-09)

- `ActionListModel.init`에 `isVoiceOverRunning: @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }`. `showBanner`는 `undo != nil`이고 `isVoiceOverRunning()`이면 저절로 숨기는 작업을 만들지 않는다. 실패 띠(실행 취소 없음)는 지금처럼 2초.
- VoiceOver가 켜진 채 남은 띠는 다음 띠가 바꾸거나 "실행 취소"를 누르면 사라진다. 띠에 `Button("닫기", systemImage: "xmark")`를 더해 VoiceOver 사용자가 닫을 수 있게 한다(VoiceOver가 켜졌을 때만 보임). 닫기는 모델의 `dismissBanner()`(띠와 실행 취소 대상을 지움).
- `ActionListView`가 `.onChange(of: model.bannerText)`에서 새 글이 있으면 `AccessibilityNotification.Announcement(<글>).post()`. 설정(`SettingsView`) 띠와 같은 방법.

### 문서

- `docs/common/screens.md`: S18 줄 "카드를 탭해 고치기" 등 고치기 진입 설명을 "더 보기 → 해보기 고치기 시트"로. 해당 줄이 없으면 S18 줄 끝에 더한다.
- `docs/design/design-system.md` "말투" 아래 고치기 규칙 줄에 이어서 "고치기 시트 틀" 한 줄: 위 취소/저장, 바뀐 게 없으면 저장 꺼짐, 상한이면 글자 수, 오류는 경고색.

## Decisions

<!-- 읽음: docs/work/2026-11-12-ios-detail-tidy/{intent,spec,report}.md (앞 폴더 결정), ios ActionDetailView·ActionDetailModel·HighlightEditSheet·HighlightDetailView·HighlightDetailModel·BookEditSheet·BookDetailModel·BookAddView·ActionEditSheet·ActionSuggestModel·ReviewView(원본 보기, 직접 입력)·ReviewModel.changePageNumber·ActionListModel·SettingsView(띠) (지금 코드), ios/ChaekmeokjaTests ActionDetailTests·BookEditTests·ReviewPhotoCardTests·HighlightPageDeleteTests·ActionSuggestFinishTests (머지된 테스트), 감사 노트 2026-11-12-ios-consistency-audit.md, 보고서 캔버스 (사용자 결정) -->
- 해보기 고치기를 더 보기 메뉴 → 시트로 옮기고 "탭해서 고치기"를 없앤다. 사용자가 채팅에서 정했다 (intent)
- 밀어서 지우기는 확인 없이 지우고 실행 취소 띠를 두는 지금 방식을 유지하고 띠만 VoiceOver에 맞춘다. 사용자가 (a)안을 골랐다 (intent)
- 고치기 시트의 저장은 위 툴바로 모은다. 문장 고치기와 S08 직접 입력이 이미 이 자리이고 iOS 시트의 표준 자리다. 아래 캡슐은 버렸다(시트 셋 중 하나뿐)
- 해보기 제안 문구 시트(`ActionEditSheet`)의 "완료"와 글자 자르기는 그대로 둔다. 서버에 저장하지 않는 동작이라 "저장"이 틀린 말이 된다. 자르기를 바꾸면 머지된 `ActionSuggestFinishTests`가 깨진다
- 해보기 상세 모델의 고치기 함수 이름과 동작은 그대로 두고 뷰만 시트로 바꾼다. 머지된 `ActionDetailTests` "MY-08 V17"이 그대로 통과한다(그 테스트는 처음 값과 같은 글을 저장 판정에 쓰지 않는다)
- 처음 값과 같으면 저장 꺼짐을 책과 해보기 상세에 더한다. 문장 시트와 원본 보기 쪽수가 이미 그렇다
- 글자 수 셈은 앞뒤 공백을 지운 `Character` 수. `canSaveEdit`의 상한 판정과 같은 값을 보여야 "넘었는데 숫자는 안 넘음"이 생기지 않는다
- S13 쪽수 검사는 `ReviewModel.isValidPageNumber`를 그대로 부른다. 규칙을 한 곳에 둔다(쪽수 범위는 서버 검증과 같은 계약 값). 새 공용 파일은 만들지 않는다
- 원본 보기 오류는 모델 공용 `message` 대신 새 `pageSaveError`에 둔다. 시트 뒤 화면에 남은 오류가 시트를 닫은 뒤 엉뚱하게 보이지 않게 한다
- VoiceOver 판정은 모델 init의 함수로 받는다. 테스트가 켜짐·꺼짐을 넣어 띠가 남는지 판정할 수 있다
- VoiceOver가 켜진 동안 띠에 "닫기"를 더한다. 저절로 닫히지 않는 띠를 사용자가 치울 수 있어야 한다(설정 띠는 화면을 떠나면 사라지지만 해보기 탭은 오래 머문다)
- 책 추가는 고치기가 아니라 새로 만드는 시트라 "추가" 버튼 자리는 두고 버리기 확인만 더한다. 문구는 "적은 내용"(고친 것이 아님)
- 지우기 전후 동작(확인 알림, 띠 유무)은 바꾸지 않는다 (intent Out of scope)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/BookEditTests.swift` "LIB-05 V26 고치기 시트: …"의 시트를 연 직후 `#expect(harness.model.canSaveEdit)` 한 줄 → `!canSaveEdit` (새 동작: V3)
- Dependencies: none

## Verify

- V1 (MY-08) 해보기 상세 불러옴 → `isEditing == false`, `startEditing()` → `isEditing == true`, `editText == content` / `cancelEditing()` → `isEditing == false`, PATCH 0번 (지금도 맞음: 모델 동작은 그대로)
- V2 (MY-08) 고치기 시작 직후(처음 값 그대로) → `canSaveEdit == false` / `"  오늘 2분만 읽기  "`(앞뒤 공백만 다름) → `false` / `"새 문구"` → `true`. 대조군: 요청 중(`saveEdit()` 응답 전) → `false`
- V3 (LIB-05) 책 고치기 시작 직후 → `canSaveEdit == false` / 저자만 "새 저자" → `true` / 제목을 원래 값 + 끝 공백 → `false`. 대조군: 제목 공백만 → `false` (지금도 맞음: 대조군만)
- V4 (MY-05) `editMaxLength` 5인 문장 고치기: `"가나다"` → `editCounterText == "3 / 5"` / `"  가나다  "` → `"3 / 5"` / 상한 nil → `editCounterText == nil`
- V5 (LIB-05, MY-08) 책 `titleMaxLength` 10: 제목 `"새 제목"` → `editTitleCounterText == "4 / 10"`, 상한 nil → `nil` / 해보기 `contentMaxLength` 5: `"다섯글자요"` → `editCounterText == "5 / 5"`, `canSaveEdit == true`, `"여섯글자예요"` → `"6 / 5"`, `canSaveEdit == false`
- V6 (MY-08) `ActionDetailView.swift`에 `"탭해서 고치기"` 0번, `onTapGesture` 0번, `Button("해보기 고치기"` 1번, `Button("해보기 지우기"` 1번, `Menu("더 보기", systemImage: "ellipsis")` 1번 / `ActionDetailEditSheet.swift`에 `navigationTitle("해보기 고치기")` 1번, `"고친 내용을 버릴까요?"` 1번, `.confirmationAction` 1번. 대조군: `ActionDetailView.swift`에 `"이 해보기를 지울까요?"` 1번 (지금도 맞음: 대조군만)
- V7 (MY-08) 상태 바꾸기 응답 전, 지우기 응답 전, 고치기 저장 응답 전 → 각각 `isMenuEnabled == false`. 대조군: 각 요청이 끝난 뒤 → `true`
- V8 (MY-05, LIB-05) `BookEditSheet.swift`에 `safeAreaInset` 0번, `.dsPrimary()` 0번, `.confirmationAction` 1번 / `HighlightEditSheet.swift`, `BookEditSheet.swift`, `ActionDetailEditSheet.swift` 각각에 `interactiveDismissDisabled` 1번이고 그 줄에 `||`가 있음(바뀜 또는 요청 중), `Button("취소"`가 든 툴바 항목에 `.disabled(` 1번. 대조군: `HighlightEditSheet.swift`에 `.confirmationAction` 1번 (지금도 맞음: 대조군만)
- V9 (CAP-06) 원본 보기 쪽수 저장 `APIError.network` → `pageSaveError == "인터넷에 연결되어 있지 않아요"`, `message == nil` / 500 → `pageSaveError == "잠시 뒤에 다시 해 주세요"`, `message == nil` / 그 뒤 성공 → `pageSaveError == nil`, 카드 쪽수 바뀜. 대조군: 성공만 → `pageSaveError == nil`, `message == nil`
- V10 (CAP-06) 500 실패 뒤 `clearPageSaveError()` → `pageSaveError == nil`. 대조군: 지우기 전에는 `"잠시 뒤에 다시 해 주세요"` / `ReviewView.swift`의 원본 보기 구조체 안에 `pageSaveError` 1번 이상, `clearPageSaveError()` 1번
- V11 (MY-05) 지금 쪽수 132인 문장: `pageText` `"132"` → `canSavePage == false` / `"200"` → `true` / `""` → `true` / `"abc"` → `false` / `"0"`, `"10000"` → `false` / `savePage()`를 `"abc"`로 → PATCH 0번, `isPageErrorPresented == false` / `"132"` 그대로 `savePage()` → PATCH 0번. 대조군: `"200"` 저장 → PATCH 1번 (지금도 맞음: 대조군만)
- V12 (MY-05) 쪽수 저장 응답 전, 문장 고치기 저장 응답 전, 지우기 응답 전 → 각각 `isMenuEnabled == false`. 대조군: 끝난 뒤 → `true`
- V13 (MY-05, MY-08, LIB-04) `HighlightDetailView.swift`, `BookDetailView.swift`, `ActionDetailView.swift` 각각에 `Menu("더 보기", systemImage: "ellipsis")` 1번 / `HighlightDetailView.swift`에 `.disabled(!model.isMenuEnabled)` 1번. 대조군: `BookDetailView.swift`에 `.disabled(!model.isMenuEnabled)` 1번 (지금도 맞음: 대조군만)
- V14 (LIB-03) 빈 시트 → `isDirty == false` / 제목 `"  "` → `false` / 제목 `"a"` → `true` / 제목 빈 채 저자 `"b"` → `true` / `BookAddView.swift`에 `"적은 내용을 버릴까요?"` 1번, `interactiveDismissDisabled(model.isDirty)` 1번
- V15 (MY-09) VoiceOver 켜짐으로 만든 목록에서 밀어서 지우기 204 → 띠 "해보기를 지웠어요", 시계를 10초 넘겨도 `bannerText != nil`, `canUndo == true`. 대조군: VoiceOver 꺼짐 → 4초 뒤 `bannerText == nil` / 켜짐에서 DELETE 500 → 실패 띠가 2초 뒤 사라짐
- V15b (MY-09) VoiceOver 켜짐, 띠가 남은 상태에서 `undo()` → `bannerText`가 지운 띠가 아님, 되살리기 요청 1번 / 다른 해보기를 또 지움 → `bannerText == "해보기를 지웠어요"`, 실행 취소 대상이 새 id / `dismissBanner()` → `bannerText == nil`, `canUndo == false`. 대조군: VoiceOver 꺼짐에서 같은 `undo()` → 되살리기 요청 1번
- V16 (MY-09) `ActionListView.swift`에 `AccessibilityNotification.Announcement` 1번 이상, `accessibilityVoiceOverEnabled` 1번 이상, `Button("닫기", systemImage: "xmark")` 1번
- V17 (MY-05, MY-08) `Chaekmeokja/Features`의 `.swift`에 `.foregroundStyle(.red)` 0번, `.tint(.red)` 0번. 대조군: 같은 셈이 `DSColor.warning`을 1번 이상 찾음 (지금도 맞음: 대조군만)
- V18 (MY-05, MY-08) `docs/design/design-system.md` "말투" 절에 `고치기 시트`가 든 줄 1번 이상 / `docs/common/screens.md`에 `탭해서 고치기` 0번, `해보기 고치기` 1번 이상

## Deferred

- 지우기 뒤 실행 취소 띠를 문장·책·해보기 상세에도 넓히는 것: 사용자가 (a)안을 골라 하지 않음
- 해보기 제안 문구 시트의 "완료"·글자 자르기: Out of scope(뜻이 다름, ACT-03)
- 고치기 시트의 화면 모양(툴바 자리, 글자 수 위치와 상한을 넘었을 때의 경고색, 다크·큰 글자)은 자동 테스트로 보지 않는다. 시뮬레이터 QA로 본다
- 책 추가 "닫기"가 `isDirty`일 때만 묻고 아니면 바로 닫히는 흐름은 소스 대조(V14)와 모델 `isDirty`로만 본다. 실제 확인 창은 시뮬레이터 QA로 본다 (Verify 다시 보기 Weak, 받아들이지 않음: 뷰 상태라 모델 판정 불가)
- 카드의 다른 자리로 고치기가 열리지 않는지는 V6 소스 대조로만 본다 (Verify 다시 보기 Weak, 낮은 위험)
- 기존 보드 `v2-ActionDetail`(카드 탭 고치기)를 메뉴·시트 모양으로 고치기: 시안 정리 때(`docs/design/README.md` "바꿀 때")
