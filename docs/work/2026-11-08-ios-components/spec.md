# Spec: iOS 디자인 시스템 컴포넌트 7종

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-foundation](../2026-11-08-ios-foundation/spec.md)
depends: none
roadmap: none
linear: SEO-26
screens: v2-Main, v2-Review, v2-ReviewLowOCR, v2-Capture, v2-CaptureBlur, v2-Action, v2-MyActions, v2-ReviewCard, v2-HighlightDetail (캔버스 버전 1794114384-b0db)

모양의 기준은 [`design-system.md`](../../design/design-system.md) "색", "글자", "간격과 모양", "컴포넌트"다. 보드는 놓인 모습을 보는 데 쓴다. 둘이 다르면 `design-system.md`를 따른다(`docs/design/README.md` 원칙).

## Design

### 놓는 곳

```
ios/Packages/DesignSystem/
├── Sources/DesignSystem/
│   ├── Tokens/          Color, Typography(문장 스타일), Spacing, Radius
│   ├── Components/      컴포넌트 7종, 파일 하나에 하나
│   ├── Gallery/         ComponentGallery (#if DEBUG)
│   └── Resources/       Colors.xcassets (커스텀 색 6개)
└── Tests/DesignSystemTests/
ios/Chaekmeokja/App/     RootView에 디버그 전용 들어가는 길
```

### 토큰 (IOS-02)

- 색: `DSColor` 네임스페이스에 `tokens.json` 이름을 lowerCamelCase로 둔다(`surfaceSunken`, `inkSecondary`, `brandTint`).
  - 시스템 색 토큰(`bg`, `surface`, `surface-sunken`, `separator`, `ink`, `ink-tertiary`, `control-off`, `action`, `on-action`)은 `design-system.md` "색" 표의 SwiftUI 색으로 잇는다.
  - 커스텀 6개(`ink-secondary`, `brand`, `brand-tint`, `on-brand`, `warning`, `warning-tint`)는 패키지의 `Colors.xcassets`에 라이트·다크·대비 증가 4값으로 둔다. 값은 `tokens.json`.
  - `danger`는 색이 아니라 `role: .destructive`로 쓴다. 토큰으로 두지 않는다.
- 간격: `DSSpacing.s1`~`s8`, `tapMin`(44). 모서리: `DSRadius.sm`·`md`·`lg`, 캡슐은 `.capsule` 모양을 쓴다.
- 글자: 시스템 텍스트 스타일을 그대로 쓴다. 문장 스타일 3개만 `SentenceStyle`(`quoteHero`, `sentence`, `sentenceMuted`, `body`)로 둔다. 글꼴과 줄 간격 값을 갖는다.

### 컴포넌트 (IOS-03~09)

모두 `public` SwiftUI `View`다. 사용하는 쪽은 값과 동작 클로저만 넘긴다. 서버 모델(API 타입)을 받지 않는다(SEO-27 화면이 옮겨 담는다).

| 컴포넌트 | 넘기는 값 | 비고 |
| --- | --- | --- |
| `DSButton` 스타일 | `.dsPrimary`, `.dsSecondary`, `.dsGlass(prominent:)` | `ButtonStyle`이 아니라 시스템 스타일을 묶은 modifier. 높이 50pt는 주요 버튼만 |
| `SentenceCard` | `text`, `source`(책 제목, 쪽), `timeText`, `placement`(`.library`·`.standalone`), `onShowAll` | 길이 등급과 줄 수는 순수 함수 `SentenceLength.tier(_:)`, `lineLimit(placement:tier:isAccessibilitySize:)` |
| `SelectRow` | `sentences: [String]`, `isSelected`, `onToggle`, `onSplit` | 묶음은 `sentences.count >= 2`. 2문장 나누기는 `onSplit`을 부를 뿐, 나누는 일은 화면이 한다 |
| `PhotoCell` | `thumbnail: Image?`, `page: Int?`, `order: Int`, `hint` | 쪽을 모르면 첫 줄 왼쪽에 "쪽 모름" |
| `ProgressBanner` | `done`, `total` | `done >= total`이면 빈 뷰 |
| `ActionCard` | `phrase`, `sourceSentence`, `isSelected: Bool?`, `onToggle` | `isSelected == nil`이면 목록용(`surface`, 체크 없음) |
| `WarningCard` | `kind`(`.blurry`·`.unreadable`), `onPrimary`, 보조 동작 목록 | 문구와 아이콘은 `kind`가 정한다 |

- 접근성 문구는 뷰 밖의 순수 함수로 만든다(`SelectRow.accessibilityText(...)`처럼). 테스트가 이 함수를 본다.
- 한글 줄바꿈: 문장 글자(SentenceCard, SelectRow, ActionCard)는 단어 단위로 끊는다(`design-system.md`). SwiftUI `Text`에 그 설정이 없어 `lineBreakStrategy = .hangulWordPriority`인 `UILabel`을 감싼 `SentenceText`로 그린다(사람이 컴포넌트 보기에서 본 뒤 정함). 줄바꿈 모양은 사람이 확인한다.

### 컴포넌트 보기 (IOS-10)

- `ComponentGallery`는 `#if DEBUG` 안에만 있다. 7종을 상태별 칸으로 보인다(예: SelectRow 선택됨·안 됨·2문장 묶음).
- 칸 목록은 데이터(`ComponentGallery.sections`)로 두고 뷰는 그 목록을 그린다. 예시 문장은 지어낸 짧은 문장이다. 실제 책 문장을 쓰지 않는다.
- 앱 `RootView`에서 `#if DEBUG`로만 툴바 버튼 "컴포넌트 보기"를 둔다. 출시 빌드에는 버튼과 화면 코드가 모두 컴파일되지 않는다.
- 시뮬레이터에서 사람이 보는 순서는 `/build`의 마지막 층에서 정한다: 앱을 빌드해 시뮬레이터에 띄우고, 라이트·다크·대비 증가·가장 큰 글자 화면을 찍어 report.md Not tested 아래에 "사람 확인 필요"로 적는다.

API, 데이터 변경: 없다.

## Decisions

- 주요 버튼 높이는 `design-system.md`의 50pt를 따른다. 캔버스 보드의 56px은 그리기용이다(`docs/design/README.md` 원칙).
- 컴포넌트 7종은 `DesignSystem` 패키지에 둔다. 앱 타깃에 두면 패키지 테스트로 볼 수 없다(ADR 0028 패키지 구조).
- 커스텀 색은 패키지 에셋 카탈로그에 둔다. 코드에 색 값을 쓰면 대비 증가를 시스템이 바꿔 주지 않는다. 앱의 AccentColor는 그대로 두고 `brand`와 같은 값으로 맞춘다.
- 검사는 모양을 이미지로 비교하지 않고, 값과 순수 함수, 크기, 접근성 문구를 본다(intent Out of scope 스냅샷). 모양은 사람이 컴포넌트 보기에서 본다.
- 크기 검사는 `UIHostingController.sizeThatFits`로 잰다. 시뮬레이터 테스트 계획 안에서 돈다.
- 색 대비 검사는 `UIColor.resolvedColor(with:)`에 화면 모드와 대비 설정을 넣어 4테마 값을 꺼내 계산한다.
- 3문장 이상 나누기 모드, "다시 합치기"는 이번에 만들지 않는다(intent Out of scope). `SelectRow`는 묶음 표시와 "나누기" 버튼, 사용자 지정 동작 "나누기"까지만.
- 컴포넌트는 API 타입에 기대지 않는다. `DesignSystem`이 `APIClient`를 import하지 않는다(모듈 방향).
- 출시 빌드에 컴포넌트 보기가 없는지는 Verify가 아니라 App-only로 둔다. 테스트 계획은 디버그 빌드로 돌아서 테스트로 볼 수 없다.
- 기능 ID는 `IOS` 영역을 이어 쓴다(IOS-01 다음).
- Dependencies: none

<!-- 읽음: docs/design/design-system.md (컴포넌트 규칙), docs/design/tokens.json (토큰 이름), ios/CLAUDE.md (테스트·패키지 규칙), 캔버스 v2-Review (놓인 모습, 버전 확인) -->

## Verify

- V1 (IOS-02) `tokens.json`의 색 토큰 16개 중 `danger`를 뺀 15개가 `DSColor`에 이름대로 있다 → 빠진 이름 0개
- V2 (IOS-02) 커스텀 색 6개를 라이트·다크·라이트 대비 증가·다크 대비 증가로 꺼냄 → 4값이 `tokens.json` 값과 같다(RGB 각 1/255 안). 대조군: 라이트와 다크 값이 서로 다르다
- V3 (IOS-02) `ink-secondary`를 `surface` 위에서 4테마로 잼 → 대비 4.5:1 이상. 대조군: 같은 방식으로 잰 `ink-tertiary`(secondaryLabel) 라이트 값은 4.5:1 미만
- V4 (IOS-02) `DSSpacing`과 `DSRadius` 값 → `tokens.json`의 space-1~8, tap-min, radius-sm·md·lg와 같다
- V5 (IOS-03) 주요·보조·유리 버튼에 글자 "저장"을 넣고 잼 → 셋 다 너비·높이 44pt 이상, 주요 버튼 높이 50pt 이상
- V6 (IOS-03) 긴 글자 "저장하고 다음으로 넘어가기" 주요 버튼을 가장 큰 접근성 크기와 너비 390pt에서 잼 → 높이가 같은 버튼의 기본 크기 높이보다 크고, 너비는 390pt 이하
- V7 (IOS-04) 문장 길이 40자, 41자, 90자, 91자(공백 포함) → `quoteHero`, `sentence`, `sentence`, `body`
- V8 (IOS-04) 91자 문장의 줄 수 제한: 서재 카드 기본 크기 → 4 / 서재 카드 접근성 크기 → 6 / 단독 화면 → 제한 없음(nil). 대조군: 40자 서재 카드 → 제한 없음
- V9 (IOS-04) 서재 카드에서 "전체 보기" → 91자 이상일 때만 보인다. 90자 이하·단독 화면에서는 없다
- V10 (IOS-05) 선택된 한 문장 행의 접근성 문구 → 문장과 "선택됨" / 선택 안 된 행 → 문장과 "선택 안 됨"
- V11 (IOS-05) 2문장 행 → "2문장 묶음" 표시와 "나누기" 버튼, 사용자 지정 동작 "나누기"가 있다. 대조군: 1문장 행에는 셋 다 없다
- V12 (IOS-05) 행에서 "나누기" 버튼을 누름 → `onSplit` 1번, `onToggle` 0번. 행의 다른 곳을 누름 → `onToggle` 1번
- V13 (IOS-05) 문장 한 줄 행을 잼 → 높이 44pt 이상
- V14 (IOS-06) 쪽 132, 순서 1 → 첫 줄 "132쪽"과 "1번째 사진". 쪽 nil → "쪽 모름". 썸네일 nil이어도 셀 높이가 썸네일 있을 때와 같다
- V15 (IOS-07) done 2, total 3 → "소화 중"과 "3장 중 2장", 막대 비율 2/3, 높이 0보다 큼 / done 3, total 3 → 높이 0(보이지 않음) / done 4, total 3 → 높이 0, 막대 비율 1 이하
- V16 (IOS-07) total 0 → 높이 0, 0으로 나누지 않는다
- V17 (IOS-08) `isSelected` true → 면 `brandTint`, 체크 `checkmark.circle.fill` / false → 면 `surface`, 체크 `circle` / nil(목록용) → 면 `surface`, 체크 없음. 셋 다 머리말 "오늘 해볼 것"
- V18 (IOS-08) 출처 문장 "기록은 생각을 다시 시작하게 한다." → 큰따옴표로 감싼 글자로 보인다
- V19 (IOS-09) `.blurry` → 아이콘 `exclamationmark.triangle`, 주요 버튼 "다시 찍기", 보조 "그대로 쓰기" / `.unreadable` → `eye.slash`, 주요 "다시 찍기", 보조 "직접 입력하기"·"건너뛰기". 두 종류 모두 주요 버튼 1개
- V20 (IOS-10) `ComponentGallery.sections` → 7종이 모두 칸을 갖고, SelectRow는 선택됨·안 됨·묶음, ActionCard는 고름·안 고름·목록용 칸이 있다
- V22 (IOS-03) `.dsPrimary`, `.dsSecondary`, `.dsGlass` → 세 갈래 모두 버튼 모양이 캡슐(`.capsule`). 대조군: `DSRadius.md` 둥근 사각형 모양과는 같지 않다
- V23 (IOS-06) hint "탭하면 원본 보기" → 그 문구와 `chevron.right`가 있다. 셀의 아무 곳(썸네일, 쪽 글자)을 누름 → 동작 1번
- V24 (IOS-08) phrase "하루 10분 쓰기" → 그 문구가 화면 글자에 있다. 고르는 카드를 누름 → `onToggle` 1번. 대조군: 목록용(`isSelected == nil`)을 누름 → `onToggle` 0번
- V25 (IOS-09) `.unreadable`에서 "다시 찍기"를 누름 → `onPrimary` 1번, 보조 동작 0번. "건너뛰기"를 누름 → 그 보조 동작 1번, `onPrimary` 0번
- V21 (IOS-02~09) 화면 문구(컴포넌트가 직접 쓰는 글자와 갤러리 예시) → 중앙점(·) 0개

## Deferred

- 출시 빌드에 컴포넌트 보기가 없는지: App-only. `/build` 마지막 층에서 Release 빌드 산출물에 `ComponentGallery` 기호가 없는지 명령으로 보고 report.md에 적는다.
- 가장 큰 글자에서 버튼 글자가 잘리지 않는지, 라이트·다크·대비 증가·투명도 줄이기·가장 큰 글자에서의 모양: 사람이 시뮬레이터 컴포넌트 보기에서 본다(`design-system.md` "확인 체크리스트").
- 3문장 이상 나누기 모드, 다시 합치기(REV-04, REV-05): S08 화면 작업.
- 직접 입력 시트, 앱 아이콘: 이번 범위 밖.
- 40자·90자 기준 조정: 서버에 쌓인 문장 길이를 본 뒤. 지금은 `design-system.md` 시작값을 코드 상수로 둔다(디자인 규칙이라 정책 값이 아니다).
