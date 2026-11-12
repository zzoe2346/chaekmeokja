# Spec: 디자인 시스템 컴포넌트와 토큰 정리

intent: [intent.md](intent.md) · previous: 2026-11-08-ios-components, 2026-11-12-ios-detail-tidy
depends: 2026-11-13-ios-edit-flow (같은 파일을 고침: ReviewView 원본 보기, ActionDetailView 카드, BookAddView 닫기, MySentencesView), 2026-11-13-ios-copy-tidy (같은 파일을 고침: ReadingView, ReviewView, SummaryView 문구)
roadmap: none
linear: SEO-61
screens: 보고서 캔버스 https://claude.ai/artifact/U8xqDBtPdFcEyLTVn9XFKp 보드 `Components.dc.html`(캔버스 버전 1794505459-bba7). 기존 보드 `v2-ReviewLowOCR`, `v2-Review`, `v2-CaptureBlur`, `v2-Capture`, `v2-CaptureOriginal`, `v2-Summary`, `v2-Main`, `v2-BookDetail`, `v2-Reading`, `v2-MyActions`, `v2-MySentences` (캔버스 버전 1794505507-1a78)

## Design

서버와 API 계약은 바꾸지 않는다. 앱과 `DesignSystem` 패키지만 바꾼다. 줄 번호는 main `55617e5` 기준(앞 두 폴더가 머지되면 밀린다).

### DS 패키지 바꿀 것

- `DSPartAction`에 `public let isEnabled: Bool`(init 기본값 `true`). 지금 부르는 곳은 그대로 컴파일된다.
- `WarningCard.init`에 `disabledSecondaries: Set<Secondary> = []`. `parts.secondaries`의 해당 항목은 `isEnabled == false`, 뷰는 그 버튼에 `.disabled(true)`.
- `dsSecondary(onSurface: Bool)`: `onSurface`면 틴트가 `surface-sunken`(흰 카드 위 흰 버튼이 사라지지 않게). `DSButtonKind.secondaryTint(onSurface:) -> DSColorToken`로 값을 연다. `dsSecondary()`는 그대로.
- 새 `StatusChip(_ text: String)`: `footnote` Semibold, `brand` 글자, `brand-tint` 면, 캡슐, 여백 가로 `s2`·세로 `s1`. `Parts`: `text`, `foreground: DSColorToken`, `background: DSColorToken`, `horizontalPadding`, `verticalPadding`. 컴포넌트 보기에 `StatusChip` 칸 묶음("읽는 중", "1장 남음").

### S08 되짚어 보기 (REV-08, REV-01)

- 인식 실패 카드(`ReviewView.swift:226-241`, `.lowOcr`·`.failed`): 직접 그린 VStack을 `WarningCard(kind: .unreadable, disabledSecondaries: model.canAddManualText ? [] : [.typeManually], …)`로. 다시 찍기 → `model.retake()`, 직접 입력하기 → 직접 입력 시트(`manualInputButton`과 같은 동작을 `startManualInput()`로 뽑아 같이 부름), 건너뛰기 → `model.skip()`. 아래 `manualRows(photo)`는 그대로.
- "소화 중" 띠(`ReviewView.swift:163-171`): `ReviewModel.progress: ReviewProgress?`(`done`, `total`, `progressText`와 같은 조건, nil이면 띠 없음)를 받아 `ProgressBanner(done:total:)`, 좌우 `s4`·위 `s2` 여백. `progressText`는 남긴다(머지된 테스트가 씀).
- 업로드 띠(`uploadBannerText`)는 DS 컴포넌트가 없어 그대로.
- 사진 카드(`ReviewView.swift:197`)의 모서리 `DSRadius.md` → `DSRadius.lg`. 문장 줄(`:419`, `:487`)은 `SelectRow` 묶음과 같은 `md`로 둔다.
- 원본 보기 "저장"(`ReviewView.swift:680`) `.buttonStyle(.glassProminent)` → `.dsGlass(prominent: true)`.
- "다음 사진"은 지금처럼 `dsPrimary`(검정 캡슐). `design-system.md` Liquid Glass 표의 "또는 `.glassProminent`"를 지운다.

### S06 촬영 (CAP-03, IOS-25, IOS-27)

- 흐림 카드(`CaptureView.swift:289-312` `blurCard`): `WarningCard(kind: .blurry, onPrimary: { model.retake() }, onSecondary: { _ in Task { await model.useAnyway() } })` + 좌우 `s4`. 카드 안 흐린 사진 썸네일은 없어진다(아래 "시안과 다른 점").
- `ConfirmButtonStyle`(`:315-340`)을 지운다. 확인 카드: "완료" `.dsPrimary()`, "다시 찍기"·"다음 쪽" `.dsSecondary(onSurface: true)`. 원본 보기(사진 위): 버튼 묶음에 `.environment(\.colorScheme, .dark)`를 걸고 "완료" `.dsPrimary()`(다크라 흰 캡슐·검정 글자), 나머지 `.dsGlass()`.
- 위 띠 "완료"(`:99`) `.buttonStyle(.glassProminent)` → `.dsGlass(prominent: true)`.
- 위 띠 `topBarContent`(`:94` HStack)에 `.dynamicTypeSize(...DynamicTypeSize.accessibility1)`. 원 모양 아이콘 버튼(닫기, 손전등)은 `dsGlass`가 캡슐이라 `.buttonStyle(.glass)` + `.circle`을 그대로 둔다(규칙상 틴트 없는 `.glass`는 허용).

### S05 독서 중 (IOS-27)

- "찍기"(`ReadingView.swift:46-54`)와 "독서 끝"(`:55-62`) 버튼에 각각 `.dynamicTypeSize(...DynamicTypeSize.accessibility1)`. 서재 "독서 시작"과 같다.

### S11 독서 완료 요약 (ACT-05, IOS-25)

- `stat(value:label:)`(`SummaryView.swift:134-141`)를 같은 파일의 `struct SummaryStatView: View`(internal)로 뽑는다. 값 `Text`에 `.lineLimit(1)` + `.minimumScaleFactor(0.6)`.
- `statsLayout`의 가로 배치를 `HStackLayout(alignment: .bottom, spacing: 0)`로. 값이 줄어도 라벨이 같은 선에 선다. 접근성 크기의 세로 쌓기는 그대로.
- 실패 카드 "다시 해 보기"(`:55-57`) `.buttonStyle(.borderedProminent).tint(DSColor.action)` → `.dsPrimary()`.

### 상태 칩 (IOS-24)

- 책 상세 `headerRow`(`BookDetailView.swift:248-253`) → `StatusChip(model.statusChipText)`.
- 서재 `pendingRow`(`LibraryView.swift:213-217`) → `StatusChip(model.chipText(for: item))`. 글자가 검정에서 `brand`로 바뀐다(`design-system.md` "화면 표기" 칩 규칙대로).

### 모서리 토큰 (IOS-26)

본문 카드·띠의 숫자 모서리를 토큰으로:

| 자리 | 지금 | 바뀜 |
| --- | --- | --- |
| `LibraryView.swift:150` 오늘의 문장 카드 | 20 | `DSRadius.lg` |
| `ActionDetailView.swift:144` 해보기 카드 | 20 | `DSRadius.lg` |
| `ActionDetailView.swift:187` 출처 문장 카드 | 16 | `DSRadius.lg` |
| `AgreementView.swift:32` 약관 카드 | 16 | `DSRadius.lg` |
| `SettingsView.swift:173`, `DeleteReasonView.swift:112` 아래 띠 | 16 | `DSRadius.lg` |
| `PhotoViewer.swift:20` 썸네일 | 6 | `DSRadius.sm` |
| `ReviewView.swift:197` 사진 카드 | `DSRadius.md` | `DSRadius.lg` |

- 그대로: `UpdateRequiredView.swift:15`(아이콘 타일 20), `SignInView.swift:25`(로고 바탕 16). 카드가 아니라 그림이다.

### 색 토큰 (IOS-26)

- `Color.accentColor` → `DSColor.brand`: `ActionDetailView.swift:110`, `BookDetailView.swift:206`, `:224`, `ActionListView.swift:170`. `ActionDetailView.swift:144`의 `Color.accentColor.opacity(0.12)` → `DSColor.brandTint`.
- `.foregroundStyle(.secondary)` → `DSColor.inkSecondary`: `SettingsView.swift:114`, `DeleteReasonView.swift:64`, `ReviewView.swift:258`, `:477`.
- `.foregroundStyle(.primary)` → `DSColor.ink`: `SettingsView.swift:118`, `:143`, `BookPickerSheet.swift:48`, `:92`.
- `.foregroundStyle(.tertiary)` → `DSColor.inkTertiary`: `SettingsView.swift:197`(바깥 링크 화살표. 다른 화면 chevron과 같은 색).

### 두 줄 행 (IOS-26)

둘째 줄 `.font(.subheadline)` + `DSColor.inkSecondary`, 두 줄 사이 `VStack(alignment: .leading, spacing: DSSpacing.s1)`:

- `BookDetailView.swift:173-177`(독서 기록 행), `:269-283`(`twoLineRow`).
- `SettingsView.swift:111-114`(계정 행).
- `AgreementView.swift:59-62`(`linkRow`).
- 이미 맞음: `LibraryView.swift:320-324`(`bookRow`), `:206-210`(`pendingRow`).
- 빼는 것: 문장 카드의 출처(`MySentenceCard`, 해보기 상세 출처 카드)는 행이 아니라 SentenceCard 규칙(`caption` + 메타 색)이다. 해보기 목록 행은 셋째 줄이 있고 둘째 줄이 문장 본문(`sentence-footnote`)이다.

### 그 밖의 버튼 (IOS-25)

- 내 문장 머리 "책으로 보기" 풀다운(`MySentencesView.swift:158`) `.buttonStyle(.bordered)` → `.dsText()`. 글자와 `chevron.down`은 그대로(HIG 풀다운 버튼).

### 닫기 버튼 (IOS-27)

- `.accessibilityLabel("닫기")`를 더한다: `ActionSuggestView.swift:35`, `ReviewView.swift:32`, `ReviewView.swift:653`.
- `BookAddView.swift:39` `Button("닫기", systemImage: "xmark")` → `Button(role: .close) { … }` + `.accessibilityLabel("닫기")`. 동작(edit-flow가 바꾼 버리기 확인 포함)은 그대로.
- 촬영의 원형 닫기(`CaptureView.swift:103-112`)는 툴바 밖이라 `role: .close`를 쓰지 않는 까닭이 주석에 있다. 그대로(이미 "닫기").

### 푸시 화면 제목 (IOS-28)

- `ActionListView.swift:44` 아래 `.navigationBarTitleDisplayMode(isRoot ? .automatic : .inline)`.
- `MySentencesView.swift:58` 아래 `.navigationBarTitleDisplayMode(bookId == nil ? .automatic : .inline)`.
- 탭 첫 화면(`isRoot`, `bookId == nil`)은 큰 제목과 탭 오브젝트 그대로.

### 문서

- `docs/design/design-system.md`:
  - "컴포넌트"에 `### StatusChip`(모양, 쓰는 곳 서재·책 상세). "화면 표기"의 칩 줄이 이것을 가리킨다.
  - Button 절 보조 버튼에 "흰 카드 위는 `dsSecondary(onSurface: true)`(`surface-sunken` 면)" 한 줄.
  - WarningCard 절에 "보조 버튼은 이유가 있으면 끌 수 있다(`disabledSecondaries`, 직접 입력 한도)" 한 줄.
  - Liquid Glass 표 "되짚어 보기 다음 사진" 줄 → "본문 검정 캡슐(`dsPrimary`)".

### 시안과 다른 점

- `v2-CaptureBlur`: 어두운 유리 카드 + 흐린 썸네일 + 가로 두 버튼 → `WarningCard`(경고색 면, 버튼 세로). 보고서 캔버스 "이후"에서 사용자가 골랐다.
- `v2-ReviewLowOCR`: 버튼이 화면 아래(직접 입력하기 흰 캡슐, 다시 찍기 검정, 건너뛰기 글자) → `WarningCard`는 카드 바로 아래 다시 찍기(주요), 직접 입력하기·건너뛰기(보조 캡슐).
- `v2-Review`: "소화 중" 가로 띠 → `ProgressBanner` 카드(막대 있음).

## Decisions

<!-- 읽음: docs/work/2026-11-12-ios-detail-tidy/{intent,spec}.md (형식, 소스 읽기 테스트 선례), work/2026-11-13-ios-edit-flow/docs 브랜치의 spec.md (겹침 피하기), docs/design/design-system.md (토큰, 컴포넌트, Button·Liquid Glass 규칙), docs/dev/testing.md "Worker and iOS", ios/CLAUDE.md, ios/Packages/DesignSystem Sources·Tests (컴포넌트 API, 머지된 테스트), ios Features 전체 grep(cornerRadius, accentColor, .secondary/.primary/.tertiary, glassProminent·borderedProminent·bordered, role: .close, navigationBarTitleDisplayMode, dynamicTypeSize), ReviewView·ReviewModel.progressText/canAddManualText·CaptureView·SummaryView·BookDetailView·LibraryView·ActionDetailView·ReadingView·MySentencesView·ActionListView (지금 코드), ios/ChaekmeokjaTests 소스 읽기 테스트(BookDetailStartSourceTests, CopyWordingTests, MySentenceCardTests, SessionBackgroundTests, HighlightMenuSourceTests), 감사 노트 2026-11-12-ios-consistency-audit.md "묶음 C"·"QA 화면에서 본 것", 보고서 캔버스 Components.dc.html, 기존 보드 v2-CaptureBlur·v2-ReviewLowOCR·v2-Summary -->
- 범위(묶음 C의 아홉 가지)는 사용자가 정했다 (intent)
- 화면 기능 ID는 그 기능의 것(REV-08, REV-01, CAP-03, ACT-05), 여러 화면에 걸친 DS 규칙은 새 IOS-24~28 (`docs/work/README.md` "기능 ID 읽는 법")
- WarningCard의 보조 버튼 끄기는 `DSPartAction.isEnabled`로 연다. Review 직접 입력은 한도(`reviewManualTextsMax`)에서 꺼져야 하고(지금 동작), 컴포넌트에 없는 기능이다. 기본값이 있어 머지된 DS 테스트와 부르는 곳이 그대로 컴파일된다
- WarningCard 보조 버튼 모양(보조 캡슐)은 바꾸지 않는다. DS가 기준이고(`design-system.md` WarningCard), 시안과의 차이는 위에 적었다
- 촬영 흐림 카드의 썸네일은 버린다. WarningCard에 그림 자리가 없고, 그림 자리를 더하면 컴포넌트 규칙이 바뀐다. 보고서 캔버스 "이후"가 썸네일 없는 카드다
- "소화 중"은 `progress`(done, total)를 새로 열고 `progressText`를 남긴다. 머지된 `ReviewLoadTests`·`ReviewPollTests`가 `progressText`를 판정한다. `ProgressBanner`의 "N장 중 M장"과 같은 문자열이라 둘이 어긋나지 않는지 V5가 본다
- 촬영 확인 카드의 보조 버튼은 새 `dsSecondary(onSurface: true)`. 카드가 `surface`라 `dsSecondary`의 `surface` 면이 보이지 않는다(지금 `ConfirmButtonStyle`이 `surface-sunken`을 쓰는 까닭). 사진 위 버튼은 다크 환경의 `dsPrimary`·`dsGlass`로 같은 모양을 낸다. 화면 전용 버튼 스타일을 두지 않는다(QA8-01)
- 되짚어 보기 "다음 사진"은 검정 캡슐 하나로 정한다. 지금 코드가 그렇고, 화면에 색 입힌 주요 동작이 생기지 않는다
- 원본 보기 "저장"은 `dsGlass(prominent: true)`. 유리 바 위 유리 버튼(겹침)은 이 폴더에서 풀지 않는다(Deferred)
- 상태 칩은 DS `StatusChip`으로 뽑는다. 같은 모양이 두 화면에 있고 "화면 표기"가 칩 규칙을 갖는다. 글자는 `brand`(규칙과 보고서 캔버스 "이후")
- S11 통계는 `lineLimit(1)` + `minimumScaleFactor(0.6)` + 아래 맞춤. `ViewThatFits`(두 모양 준비)보다 짧고, 값이 줄어도 라벨 선이 맞는다. 판정은 `SummaryStatView`를 띄워 잰 높이로 한다(DSButtonTests의 `measure`와 같은 방법). 라벨이 같은 선인지는 V9의 `HStackLayout(alignment: .bottom`이 맡고, 실제 선은 시뮬레이터 QA로 본다
- 문장 줄과 직접 입력 칸 등 카드 안 작은 면의 `DSRadius.md`는 그대로 둔다. 본문 카드만 `lg`(규칙 "고정(본문 카드 16pt)")
- 내 문장 풀다운은 `dsText()`. `dsSecondary`는 `.headline`·large 크기라 섹션 머리에 크다. HIG 풀다운 버튼은 글자 + 화살표다
- 닫기의 VoiceOver 이름은 `role: .close`의 시스템 이름에 맡기지 않고 "닫기"로 적는다. 이미 4곳(`ReviewCardView`, `PhotoViewer`, `BookFilterSheet`, `BookPickerSheet`)이 그렇고 소스로 판정할 수 있다
- 푸시 화면 제목은 부른 쪽(책 상세 inline)에 기대는 `.automatic` 대신 inline을 적는다. 화면을 어디서 열어도 같다
- 앱 소스 대조는 `TabBarKeptTests`처럼 `ios/Chaekmeokja/Features`의 `.swift`를 읽어 센다 (ios-detail-tidy와 같음)
- 고칠 머지된 테스트: 없음. `git grep`(ChaekmeokjaTests, Packages/*/Tests)으로 `progressText`, `statusChipText`, `chipText`, `readTimeText`, `cornerRadius`, `accentColor`, `glassProminent`, `borderedProminent`, `ConfirmButtonStyle`, `role: .close`, `navigationBarTitleDisplayMode`, `"글자를 잘 읽지"`, `"흐리게 찍"`, `"소화 중"`을 봤다. 모델 값은 바꾸지 않고, 소스 읽기 테스트(`BookDetailStartSourceTests`의 BookDetailView `.dsGlass(prominent: true)`·`accessibility1` 각 1번)는 이 폴더가 BookDetailView에 그 둘을 더하지 않아 그대로 통과한다. `ComponentGalleryTests` "7종"은 칸 묶음이 하나 늘어도 통과한다
- Dependencies: none

## Verify

- V1 (REV-08) `WarningCard(kind: .unreadable, disabledSecondaries: [.typeManually], …).parts.secondaries` → 제목 `["직접 입력하기", "건너뛰기"]`, `isEnabled` `[false, true]` / `disabledSecondaries` 없이 → `[true, true]`. 대조군: `.blurry` 기본 → 제목 `["그대로 쓰기"]`, `[true]`, 주요 "다시 찍기"
- V2 (REV-08) `ReviewView.swift`에 `WarningCard(` 1번, `kind: .unreadable` 1번, `disabledSecondaries: model.canAddManualText ? [] : [.typeManually]` 1번, `"글자를 잘 읽지 못했어요"` 0번 / `WarningCard(` 호출 본문(여는 괄호부터 짝 닫는 괄호까지)에 `model.retake()` 1번, `model.skip()` 1번 / DS `WarningCard.swift`에 `.disabled(` 1번 이상. 한도 판정은 `ReviewManualInputTests`가 이미 본다. 대조군: `manualInputButton` 1번 이상 (지금도 맞음: 대조군만)
- V3 (CAP-03) `CaptureView.swift`에 `WarningCard(` 1번, `kind: .blurry` 1번, `onPrimary: { model.retake() }` 1번, `WarningCard(` 호출 본문에 `useAnyway()` 1번, `"흐리게 찍혔어요"` 0번, `blurCard` 0번. 대조군: 흐림 점수 0.29(기준 0.3) → `card == .blur`, 0.3 → `.thumbnail` (지금도 맞음: 모델 동작은 그대로)
- V4 (REV-01) 사진 3장 중 2장 소화(`ready`, `low_ocr`, `processing`) → `progress == ReviewProgress(done: 2, total: 3)`, `ProgressBanner(done: 2, total: 3).parts.countText == progressText == "3장 중 2장"` / 셋 다 `ready` → `progress == nil`, `progressText == nil`
- V5 (REV-01) `ReviewView.swift`에 `ProgressBanner(` 1번, `model.progressText` 0번. 대조군: `uploadBannerText` 1번 이상 (지금도 맞음: 대조군만)
- V6 (IOS-24) `StatusChip("읽는 중").parts` → `text == "읽는 중"`, `foreground == .brand`, `background == .brandTint`, `horizontalPadding == 8`, `verticalPadding == 4` / `ComponentGallery.sections`에 `component == "StatusChip"`이고 칸이 1개 이상
- V7 (IOS-24) `BookDetailView.swift`에 `StatusChip(model.statusChipText)` 1번, `accentColor.opacity` 0번 / `LibraryView.swift`에 `StatusChip(model.chipText(for: item))` 1번, `.background(DSColor.brandTint, in: .capsule)` 0번. 대조군: 읽는 중인 책 `statusChipText == "읽는 중"`, 다 읽은 책 `"다 읽음"` (지금도 맞음: 대조군만)
- V8 (ACT-05) 너비 120pt, 글자 크기 `.large`에서 `SummaryStatView(value: "1시간 16분", label: "읽은 시간")` 높이 ≤ `SummaryStatView(value: "0장", label: "찍은 사진")` 높이 + 0.5. 대조군: 같은 너비에서 `Text("1시간 16분").font(.title.bold())`(줄 제한 없음) 높이 > `Text("0장").font(.title.bold())` 높이
- V9 (ACT-05) `SummaryView.swift`에 `HStackLayout(alignment: .bottom` 1번, `struct SummaryStatView` 1번, `.lineLimit(1)` 1번 이상, `.minimumScaleFactor(` 1번 이상. 대조군: `ReadTime.text(seconds: 4560) == "1시간 16분"` (지금도 맞음: 대조군만)
- V10 (IOS-25) `ios/Chaekmeokja/Features`의 `.swift`에 `.borderedProminent` 0번, `.glassProminent` 0번, `.buttonStyle(.bordered)` 0번, `ConfirmButtonStyle` 0번. 대조군: 같은 셈이 `.buttonStyle(.glass)`를 1번 이상 찾음 (지금도 맞음: 대조군만)
- V11 (IOS-25) `DSButtonKind.secondaryTint(onSurface: true) == .surfaceSunken`, `(onSurface: false) == .surface` / `Button("다시 찍기") {}.dsSecondary(onSurface: true)` 잰 크기 너비·높이 44 이상
- V12 (IOS-25) `CaptureView.swift`에 `.dsSecondary(onSurface: true)` 1번 이상, `.environment(\.colorScheme, .dark)` 1번 이상, `.dsGlass(prominent: true)` 1번 / `ReviewView.swift`에 `.dsGlass(prominent: true)` 1번 / `SummaryView.swift`에 `.dsPrimary()` 1번 이상 / `MySentencesView.swift`에 `.dsText()` 1번 이상
- V13 (IOS-26) `Features`의 `.swift`에서 `cornerRadius: ` 뒤가 숫자인 곳이 `UpdateRequiredView.swift` 1번, `SignInView.swift` 1번뿐(다른 파일 0번) / `ReviewView.swift`의 `func photoCard` 본문(다음 `func`까지)에 `DSRadius.lg` 1번, `DSRadius.md` 0번. 대조군: `LibraryView.swift`, `ActionDetailView.swift`, `AgreementView.swift` 각각에 `DSRadius.lg` 1번 이상
- V14 (IOS-26) `Features`의 `.swift`에 `Color.accentColor` 0번, `.foregroundStyle(.secondary)` 0번, `.foregroundStyle(.primary)` 0번, `.foregroundStyle(.tertiary)` 0번. 대조군: 같은 셈이 `DSColor.brand`, `DSColor.inkSecondary`를 각각 1번 이상 찾음 (지금도 맞음: 대조군만)
- V15 (IOS-26) `BookDetailView.swift`, `SettingsView.swift`, `AgreementView.swift`에 `VStack(alignment: .leading, spacing: 2)` 0번 / `BookDetailView.swift`의 `func twoLineRow` 본문에 `.font(.subheadline)` 1번, `.font(.footnote)` 0번 / `AgreementView.swift`의 `func linkRow` 본문에 `.font(.subheadline)` 1번 / `BookDetailView.swift`에 `VStack(alignment: .leading, spacing: DSSpacing.s1)` 2번 이상, `Text(row.highlightCountText)` 다음 줄이 `.font(.subheadline)` / `SettingsView.swift`에 `VStack(alignment: .leading, spacing: DSSpacing.s1)` 1번 이상, `Text(email).font(.footnote)` 0번. 대조군: `LibraryView.swift`에 `VStack(alignment: .leading, spacing: DSSpacing.s1)` 1번 이상 (지금도 맞음: 대조군만)
- V16 (IOS-27) `ReadingView.swift`에 `.dynamicTypeSize(...DynamicTypeSize.accessibility1)` 2번, `CaptureView.swift`에 1번이고 그 1번이 `var topBarContent` 본문(다음 `private var`/`private func`까지) 안. 대조군: `LibraryView.swift`에 1번 (지금도 맞음: 대조군만)
- V17 (IOS-27) `Features`의 `.swift`에서 `Button(role: .close)` 8번이고, 그 줄부터 3줄 안에 `.accessibilityLabel("닫기")`가 없는 곳 0번 / `BookAddView.swift`에 `Button("닫기", systemImage: "xmark")` 0번. 대조군: `CaptureView.swift`에 `.accessibilityLabel("닫기")` 1번 (지금도 맞음: 대조군만)
- V18 (IOS-28) `ActionListView.swift`에 `.navigationBarTitleDisplayMode(isRoot ? .automatic : .inline)` 1번, `MySentencesView.swift`에 `.navigationBarTitleDisplayMode(bookId == nil ? .automatic : .inline)` 1번. 대조군: `ActionListView.swift`에 `.tabObject(title: title, isShown: isRoot)` 1번 (지금도 맞음: 대조군만)
- V19 (IOS-24, IOS-25) `docs/design/design-system.md`에 `### StatusChip` 1번, `dsSecondary(onSurface: true)` 1번 이상, `disabledSecondaries` 1번 이상 / Liquid Glass 절(다음 `## `까지)의 "다음 사진" 줄에 `glassProminent` 0번

## Deferred

- `SelectRow`를 S08에 쓰기: 되짚어 보기 줄은 "추천" 꼬리표, 핵심 문장일 때 글자 스타일(`.sentence`/`.body`), 묶음 문장 사이마다 나누기(QA6-02, DS 규칙의 펼침 방식과 다름), 줄 사이 "다시 잇기", 문장 불러오는 중 문구, 고른 한 문장 줄의 `brand-tint` 면, `brand` 체크가 있다. 지금 `SelectRow`(`sentences`, `isSelected`, `onToggle`, `onSplit` 하나, `action` 체크)에는 없다. 필요한 DS 변경: `tag: String?`, `style: SentenceStyle`, `onSplit(after:)`(경계마다), 고른 줄 면, 체크 색. `design-system.md` SelectRow 절(나누기 방식)부터 QA6-02에 맞춰 고쳐야 해 따로 폴더로
- `PhotoCell`을 S08 사진 카드에 쓰기: `PhotoCell`은 `Image?`를 받는데 S08 썸네일(`ReviewThumbnail`)은 기기 파일·원본을 비동기로 줄여 그리는 뷰이고, 누르면 원본을 받아 연다(비동기). DS 변경(썸네일 자리를 뷰로, 쪽 글 `pageText` 그대로 받기)이 필요하다. 이 폴더는 모서리만 `lg`로 맞춘다
- `SentenceCard`: 서재 오늘의 문장과 내 문장 카드는 `D-Merged`·`Quote-Mark` 1안(2026-11-10 library-refresh)으로 DS 카드와 다른 모양을 사용자가 골랐다. DS 카드를 그 모양으로 고칠지 먼저 정해야 한다
- `ActionCard`: S10 제안 카드는 카드마다 "문구 고치기" 연필 버튼과 출처 문장 여러 개(`sourceTexts`)가 있다. `ActionCard`는 출처 하나, 고치기 없음
- 촬영 흐림 카드에서 흐린 사진 보기: WarningCard에 그림 자리가 없어 이 폴더에서 빠진다. 필요하면 WarningCard에 그림 자리를 더하는 일로
- 원본 보기 유리 바 위 유리 "저장"(겹침, `design-system.md` "유리 위에 유리를 겹치지 않는다"): 바 모양을 정하는 일로
- 아래 단일 주요 버튼의 `fullWidth`와 `safeAreaBar`/`safeAreaInset`/VStack 섞임, 해보기 목록 체크 햅틱: 감사 묶음 C의 나머지, 사용자가 범위에서 뺐다
- 화면 모양(경고 카드 자리, 칩 색, 통계 줄임, 다크·대비 증가·큰 글자)은 자동 테스트로 다 보지 않는다. 시뮬레이터 QA로 본다(`design-system.md` "확인 체크리스트")
- 기존 보드 `v2-CaptureBlur`, `v2-ReviewLowOCR`, `v2-Review`를 WarningCard·ProgressBanner 모양으로 고치기: 시안 정리 때(`docs/design/README.md` "바꿀 때")
