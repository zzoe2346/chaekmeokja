# Spec: 되짚어 보기 문장 고르기·나누기·잇기 움직임

intent: [intent.md](intent.md) · previous: 2026-11-09-ios-reading-session (S08 고르기·묶음), 2026-11-13-ios-ds-components (`DSCheckMark`, S08 문장 사이 나누기 QA6-02)
depends: none
roadmap: none
linear: SEO-103
screens: `v2-Review`, `v2-ReviewSplit`, `v2-ReviewMore` (캔버스 https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2, 버전 1794650168-8543). 멈춘 모양은 보드 그대로. 움직임은 시안에 없어 이 spec을 따른다

## Design

서버·API·데이터 변경 없음. 앱 화면 두 파일, DS 컴포넌트 한 파일, 문서 두 파일.

### 움직임 규칙 (S08)

| 무엇 | 값 |
| --- | --- |
| 줄 모양이 바뀔 때(고르기, 풀기, 나누기, 다시 잇기) | `Animation.smooth(duration: 0.4)`. 이름 `rowMotion`. `model.rows`와 `model.pageRows`에 건다 |
| 사라지는 줄 | `.opacity`, `.easeOut(duration: 0.08)` |
| 나타나는 줄 | `.opacity`, `.easeOut(duration: 0.24).delay(0.12)` |
| 두 줄을 하나로 묶는 전환 | `AnyTransition.asymmetric(insertion:removal:)`. 이름 `rowTransition` |
| 펼치기·접기(`isShowingOtherSentences`) | 그대로 `.smooth` |

### `ReviewView.swift`

- 접힌 목록과 펼친 목록의 `ForEach` id는 `\.element.range.start`. 나누거나 이어도 위 줄은 같은 줄로 남아 늘고 준다.
- 줄마다 `VStack(spacing: 0) { 이음 칸(첫 줄 빼고); 줄 }`에 `.transition(Self.rowTransition)`.
- **이음 칸(`joinSlot`)**: "다시 잇기"를 `if`로 넣고 빼지 않는다. 늘 두고 `shows`일 때만 높이 44, 투명도 1, 아래 여백(접힌 목록 `s3`, 펼친 목록 `s2`). 아니면 높이 0, `.clipped()`, 누르기 꺼짐, VoiceOver 숨김.
- **`shows` 조건**: 왼쪽 줄과 오른쪽 줄이 둘 다 골라져 있고 `left.end + 1 == right.start`. 순수 함수 `ReviewJoin.shows(left:leftSelected:right:rightSelected:)`(앱 타깃, `internal`)로 둬 테스트한다.
- **묶음 문장 사이 칸**: 고름과 상관없이 같은 `Button` 하나. 안에 점선과 "나누기" 캡슐을 겹쳐 늘 둔다.
  - 골라짐: 높이 44, 점선 투명도 1, 캡슐 투명도 1·크기 1. 누르면 `model.cut`.
  - 안 골라짐: 높이 `s2 * 2 + 1`, 점선 투명도 0.5, 캡슐 투명도 0·크기 0.6. 누르면 묶음 고르기(`onToggle`). 묶음 다른 곳을 누른 것과 같다.
  - 누를 때 할 일은 순수 함수 `ReviewCutTap.action(isSelected:) -> ReviewCutTap.Action`(`.cut`, `.toggle`)이 정하고, 버튼은 그 값으로 `model.cut` 또는 `onToggle()`을 부른다.
  - 묶음 줄 본문(문장 `ForEach` 안)에는 `if isSelected` 분기를 두지 않는다. 체크는 첫 줄만 `checkMark(isSelected)`, 둘째 줄부터 같은 폭 `Color.clear`.
  - 캡슐 뒤에 줄 바탕색(골라짐 `brandTint`, 안 골라짐 `surface`) 띠를 깔아 점선을 가린다.
- **체크**: `checkMark(_:)`는 `DSCheckMark(isOn:font: nil)`에 폭 `checkColumnWidth`만 준다. 시제품의 `showsCheck`, `sentenceInset` 분기, `SelectionCard`, `showsBorder`는 지운다. 줄 바탕은 main처럼 `.background(isSelected ? brandTint : surface, in: .rect(cornerRadius: DSRadius.md))`.
- **묶기 알림 띠(QA6-01 `mergeNotice`)**: `VStack`의 한 칸이 아니라 `ScrollView`의 `.overlay(alignment: .bottom)`에 띄우고 아래 `s2`. 띠가 나오고 사라질 때 목록 높이가 바뀌어 문장이 들썩이지 않게.
- `matchedGeometryEffect`, `@Namespace`는 쓰지 않는다.

### `DSCheckMark.swift` (IOS-32)

- `body`는 `ZStack`: 빈 원(`circle`, `controlOff`)을 늘 그리고, 그 위에 채운 체크(`checkmark.circle.fill`, `brand`)를 `isOn`일 때 크기 1·투명도 1, 아닐 때 크기 0.3·투명도 0.
- 크기와 투명도는 공개 순수 함수 `DSCheckMark.scale(isOn:reduceMotion:)`, `DSCheckMark.opacity(isOn:)`가 정하고 `body`는 그 값만 쓴다.
- `.contentTransition(.symbolEffect(.replace))`를 지운다. 기호를 바꿔 끼우면 움직이는 부모를 따라가지 않아 잔상이 남는다.
- 동작 줄이기(`accessibilityReduceMotion`)가 켜져 있으면 크기는 늘 1이고 투명도만 바뀐다.
- `symbol`, `color` 공개 값과 `init(isOn:font:)`은 그대로 둔다. 해보기 제안 카드(`ActionCard`), 해보기 목록, 책 상세, 문장 상세, 동의 화면은 고치지 않고 이 모양을 받는다.
- `.accessibilityHidden(true)`, `.font(font)`는 `ZStack`에 그대로.

### 문서

- `docs/design/design-system.md` SelectRow "문장 묶음" 절을 지금 동작으로 고친다.
  - 나누기: 고른 묶음은 문장 사이마다 점선 가운데 "나누기" 캡슐(44pt). 누르면 그 자리에서 갈라진다. 고르지 않은 묶음은 끊기지 않은 옅은 점선만.
  - 나눈 자리: 바로 붙은 두 고른 줄 사이에 "다시 잇기". 누르면 다시 하나로.
  - "여기서 나누기", "완료", "나눴어요", "다시 합치기"는 지운다.
  - 직접 고르기 줄은 펼친 목록에만 해당한다고 적고, 접힌 목록과 다른 점은 `open-questions.md`를 가리킨다.
- 같은 문서 컴포넌트 절 앞에 `## 움직임` 절을 새로 둔다.
  - 모양이 바뀌는 동안 조각을 새로 넣고 빼지 않는다. 늘 두고 높이, 투명도, 크기만 바꾼다(`if`로 넣고 빼기, 기호 바꿔 끼우기, `matchedGeometryEffect` 피하기).
  - 줄이 커지고 줄 때 0.4초 `smooth`. 사라지는 것은 0.08초로 빨리, 나타나는 것은 0.12초 뒤 0.24초.
  - 띠·알림은 목록 칸을 차지하지 않고 위에 띄운다.
  - 동작 줄이기에서는 크기 변화를 빼고 투명도만.
- `docs/open-questions.md` "기획"에 B1 한 줄: 접힌 목록은 이웃을 따로 두고 "다시 잇기", 펼친 목록은 이어 고르면 자동 묶음. 한 규칙으로 맞출지는 시제품으로 써 본 뒤 정한다.

## Decisions

- 읽음: `git diff origin/main spike/ios-review-motion` (시제품. 저장소 주인이 폰에서 써 보고 고른 C안과 0.4초)
- 읽음: `ios/Packages/DesignSystem/Sources/DesignSystem/Components/DSCheckMark.swift`, `ActionCard.swift` (DSCheckMark 공개 값을 누가 쓰나)
- 읽음: `ios/ChaekmeokjaTests/*`, `ios/Packages/DesignSystem/Tests/*` grep (DSCheckMark, ReviewView 소스 검사, design-system.md 문서 검사)
- 체크는 `DSCheckMark` 자체를 바꾼다 (intent Q2. 디자인 시스템 규칙 "고르기 표시는 모두 DSCheckMark")
- 시제품의 B안 분기(`showsCheck`, `SelectionCard`, `showsBorder`)는 지운다 (C안으로 정함. 테두리는 Out of scope)
- 이음 칸 조건, 사이 칸 누름, 체크 크기·투명도를 순수 함수로 뺀다 (뷰 안 조건은 소스 검사밖에 못 함. 값으로 판정하려고. Verify 다시 보기 지적)
- 움직임 시간은 `ReviewView`의 `private static` 상수 (정책 숫자가 아니라 화면 값. `/app-config`로 받지 않는다)
- 잔상이 없다는 것 자체는 자동 테스트로 판정하지 않는다. 잔상을 만드는 코드 꼴(`if`로 넣고 빼기, 기호 바꿔 끼우기, matchedGeometry)이 없음을 소스 검사로 본다. 눈 확인은 `/build`가 시뮬레이터 녹화로 하고 report.md에 적는다 (프레임 비교는 기기 속도에 따라 흔들린다)
- 묶기 알림 띠를 overlay로 옮긴다 (띠가 칸을 차지하면 나오고 사라질 때 목록이 들썩인다. 시제품에서 확인)
- 고르지 않은 묶음의 사이 칸을 누르면 묶음을 고른다 (design-system "행 전체를 누를 수 있다". main은 이 칸이 4pt 빈칸이라 누를 곳이 아니었다)
- 고칠 머지된 테스트: 없음. 시제품 브랜치(main 92a423f 기준 `ReviewView.swift`만 바꿈)에서 앱 테스트 530개가 통과했다. DS 패키지 테스트에는 `DSCheckMark`의 모양·`contentTransition`을 보는 줄이 없다(`ActionCardTests`의 `checkSymbol`은 `ActionCard.Parts` 값이라 그대로)
- 시제품 브랜치는 main 뒤에 있다. `/build`는 main에서 새로 만들고 시제품 diff를 옮겨 온다 (사용자 가이드 #407 등이 시제품 뒤에 머지됨)
- Dependencies: none

## Verify

- V1 (REV-02~06·11) `ReviewView.swift`(주석 줄 뺌)에 `Animation.smooth(duration: 0.4)` 1번, `.animation(Self.rowMotion, value: model.rows)` 1번, `.animation(Self.rowMotion, value: model.pageRows)` 1번. 대조군: `.animation(.smooth, value: model.rows)` 0번, `.animation(.smooth, value: model.isShowingOtherSentences)` 1번
- V2 (REV-02~06·11) 같은 소스에 `.easeOut(duration: 0.08)` 1번, `.easeOut(duration: 0.24).delay(0.12)` 1번, `.transition(Self.rowTransition)` 2번(접힌 목록, 펼친 목록)
- V3 (REV-02~06·11, REV-14) 같은 소스에 `ForEach(Array(rows.enumerated()), id: \.element.range.start)` 2번, `ForEach(Array(rows.enumerated()), id: \.element.id)` 0번
- V4 (REV-04) `ReviewJoin.shows`: [3,4] 골라짐 + [5,5] 골라짐 → true / [3,4] 골라짐 + [5,5] 안 골라짐 → false / [3,4] 안 골라짐 + [5,5] 골라짐 → false / [3,4] + [6,6] 둘 다 골라짐 → false
- V5 (REV-04) `ReviewView.swift`(주석 줄 뺌)에 `joinButton(` 호출은 `joinSlot` 안 1번뿐, `joinSlot(` 호출 2번, `.allowsHitTesting(shows)` 1번, `.accessibilityHidden(!shows)` 1번. 대조군: `if offset > 0, rows[offset - 1].isSelected` 꼴 0번
- V6 (REV-04, REV-05) 같은 소스의 묶음 줄에 "나누기" `Text` 1번, `.scaleEffect(isSelected ? 1 : 0.6)` 1번, `.opacity(isSelected ? 1 : 0)` 1번(캡슐), `.opacity(isSelected ? 1 : 0.5)` 1번(점선), `.frame(height: isSelected ? 44 : DSSpacing.s2 * 2 + 1)` 1번, `Color.clear.frame(height: DSSpacing.s1)` 0번. 대조군: 묶음 줄 본문(`texts.enumerated()` `ForEach` 안, `.accessibilityActions` 밖)에 `if isSelected` 0번
- V7 (REV-04) 나눈 뒤 다시 잇기: [3,5]를 4 뒤에서 나눔 → [3,4], [5,5] 둘 다 골라짐이고 `ReviewJoin.shows` true / 다시 잇기 → [3,5] (지금도 맞음: 모델 동작은 QA6-02 `ReviewBundleTests`가 이미 봄. `shows` 부분만 새로)
- V8 (REV-02~06·11) 같은 소스에 `.overlay(alignment: .bottom)` 안에 `mergeBanner(` 1번, 그 밖의 `mergeBanner(` 호출 0번. 대조군: `mergeNotice`가 생기고 "따로 두기"에 사라지는 모델 테스트(지금도 맞음: `ReviewBundleTests` QA6-01)
- V9 (IOS-32) 같은 소스에 `matchedGeometryEffect` 0번, `@Namespace` 0번, `showsCheck` 0번, `SelectionCard` 0번, `showsBorder` 0번, `Image(systemName: off.symbol)` 0번, `DSCheckMark(` 1번 이상
- V10 (IOS-32) `DSCheckMark.swift`(주석 줄 뺌)에 `contentTransition` 0번, `ZStack` 1번, `scaleEffect(` 1번, `accessibilityReduceMotion` 1번, `"circle"` 1번, `"checkmark.circle.fill"` 1번
- V16 (IOS-32) `DSCheckMark.scale(isOn:reduceMotion:)`: (true, false) → 1 / (false, false) → 0.3 / (false, true) → 1 / (true, true) → 1. `DSCheckMark.opacity(isOn:)`: true → 1 / false → 0
- V11 (IOS-32) `DSCheckMark(isOn: true).symbol` → `checkmark.circle.fill`, `.color` → `.brand` / `DSCheckMark(isOn: false).symbol` → `circle`, `.color` → `.controlOff` (지금도 맞음: 공개 값은 그대로)
- V12 (IOS-32) 다른 화면은 고치지 않음: `ActionListView.swift`, `AgreementView.swift`, `BookDetailView.swift`, `HighlightDetailView.swift`, `ActionCard.swift`에 `DSCheckMark(` 1번 이상, `contentTransition` 0번 (지금도 맞음: 이미 DSCheckMark를 쓴다)
- V13 (IOS-32) `design-system.md`의 `### SelectRow`부터 다음 `### `까지에 "다시 잇기" 1번 이상, "여기서 나누기"·"다시 합치기"·"나눴어요" 0번, `checkmark.circle.fill` 1번 이상. 대조군: 문서 전체에 `### SelectRow` 1번
- V14 (IOS-32) `design-system.md`에 `## 움직임` 1번, 그 절에 "0.4" 1번 이상, "0.08" 1번 이상, "동작 줄이기" 1번 이상, `matchedGeometryEffect` 1번 이상. 대조군: `## 컴포넌트`가 `## 움직임`보다 뒤
- V17 (REV-04, REV-05) `ReviewCutTap.action(isSelected: true)` → `.cut` / `ReviewCutTap.action(isSelected: false)` → `.toggle`. 같은 소스에 `ReviewCutTap.action(` 1번이고 그 결과로 `model.cut(range, after:` 1번, `onToggle()` 1번을 부른다
- V18 (REV-02~06·11) 같은 소스의 묶음 줄 본문에 `checkMark(` 1번이고 `offset == 0` 분기 안, `Color.clear.frame(width: Self.checkColumnWidth` 1번. 대조군: 한 문장 줄(`rowLabel`)에도 `checkMark(` 1번
- V15 (IOS-32) `docs/open-questions.md` "## 기획" 절에 "다시 잇기"와 "자동 묶음"이 함께 든 줄 1개

## Deferred

- B1 묶기 규칙 통일: `open-questions.md`에 둔다. 정하려면 따로 시제품을 만든다.
- 잔상이 없는지 자동 판정(녹화 프레임 비교). 기기 속도에 따라 흔들려 테스트로 두지 않는다. `/build`가 녹화로 눈 확인하고 report.md Not tested에 적는다.
- 큰 글자·다크·대비 증가에서 "나누기" 캡슐과 이음 칸 높이 44가 넘치는지. `design-system.md` "확인 체크리스트"대로 `/build`가 눈으로 본다.
- `ds-components` spec 160줄의 "DS SelectRow 절 고치기"는 이 폴더가 맡는다. 그 밖의 SelectRow 컴포넌트(S08이 쓰지 않는 DS `SelectRow`)는 고치지 않는다.
