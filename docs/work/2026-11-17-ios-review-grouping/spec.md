# Spec: 되짚어 보기 문장 묶기를 버튼 하나로

intent: [intent.md](intent.md) · previous: 2026-11-17-ios-review-motion (이음 칸 `joinSlot`, 나누기 캡슐, 움직임), 2026-11-09-ios-reading-session (REV-14 펼친 목록)
depends: none
roadmap: none
linear: SEO-104
screens: `v2-Review`, `v2-ReviewMore`, `v2-ReviewSplit` (캔버스 https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2, 버전 1794908961-80f8). 보드는 QA6 전 모양("여기서 나누기", "완료")이라 캡슐 모양은 이 spec과 `design-system.md`를 따른다

## Design

서버·API·데이터 변경 없음. 고른 범위(`selections`)를 저장하는 모양은 같아서 이미 나간 앱과 서버는 그대로다. 앱 두 파일(+ 주석 한 파일), 문서 세 파일.

### `ReviewModel.swift`

- `PhotoSelection.tap(_:)`: 든 범위가 있으면 그 범위를 뺀다(그대로). 없으면 `ReviewRange(start: idx, end: idx)` 하나만 넣고 `normalize()`. 왼쪽·오른쪽 이웃과 합치지 않는다.
- `ReviewModel.tapSentence(idx:)`: `changeCurrent { $0.tap(idx) }` 한 줄. 알림 띠를 만들지 않는다.
- 지운다: `struct MergeNotice`, `mergeNotice`, `notifiedMergePhotos`, `keepApart()`, `dismissMergeNotice()`, 사진을 넘길 때 `mergeNotice = nil` 하던 줄.
- 주석의 "다시 잇기"를 "묶기"로 고친다(`join` 위, `ReviewModel.join` 위).

### `ReviewView.swift`

- 알림 띠를 지운다: `ScrollView`의 `.overlay(alignment: .bottom) { if let notice = model.mergeNotice { … } }`, `.animation(.smooth, value: model.mergeNotice)`, `mergeBanner(_:)`와 그 안의 3초 타이머.
- **묶기 캡슐**(`joinButton`): `Label("묶기", systemImage: "link")`. 바탕 `.background(DSColor.surface, in: Capsule())`, 테두리 `brand` 1pt, 글자 `footnote` semibold `brand`, 최소 높이 44. 점선은 없다. 이음 칸(`joinSlot`)의 늘 두고 높이·투명도만 바꾸는 방식은 그대로.
- **나누기 캡슐**(`bundleRow` 사이 칸): `Text("나누기")`를 `Label("나누기", systemImage: "scissors")`로. 바탕·테두리·글자는 묶기와 같다(`surface` 바탕은 이미 있음). 점선, `.scaleEffect(isSelected ? 1 : 0.6)`, `.opacity`, 칸 높이는 그대로.
- 주석의 "다시 잇기"를 "묶기"로.

### `ReviewRowRules.swift`

- `ReviewJoin` 주석의 "다시 잇기"를 "묶기"로. 동작은 그대로.

### 문서

- `docs/design/design-system.md` SelectRow "문장 묶음" 절:
  - **직접 고르기**: 두 목록 모두 문장을 누르면 그 문장만 골라진다. 저절로 묶이지 않는다. 바로 붙은 두 고른 줄 사이의 "묶기"로만 잇는다. `open-questions.md` 링크를 지운다.
  - **나누기**: 캡슐에 `scissors` 아이콘을 글자 앞에 둔다.
  - **다시 잇기** 줄을 **묶기**로: "묶기" 캡슐(`link` 아이콘, 점선 없음, 바탕 `surface`). 누르면 한 행이 된다.
  - 접근성 줄의 "다시 잇기"를 "묶기"로.
- `docs/open-questions.md` "기획"의 B1 줄을 지운다(정했으므로, `docs/CLAUDE.md` "결정").
- `docs/common/events.md`: `group\_split / group\_rejoined` 줄을 `group\_split / group\_joined`, 설명 "나누기·묶기"로.

## Decisions

- 읽음: `git diff origin/main spike/ios-review-b1` (시제품. 저장소 주인이 폰에서 써 보고 고른 B1 안 1, "묶기", 가위 아이콘, 같은 바탕)
- 읽음: 시제품 브랜치 전체 테스트 결과(앱 560개 중 10개 실패. 아래 "고칠 머지된 테스트"의 근거)
- 읽음: 캔버스 `v2-ReviewMore`, `v2-ReviewSplit` (버전 1794908961-80f8. 펼친 목록 보드는 이웃을 따로 그린다. 나누기 보드는 QA6 전 모양)
- 읽음: 시안 비교용 아티팩트 https://claude.ai/artifact/FCX6ubmbPVAaUPetH7DEKY (A안 가위 아이콘)
- 알림 띠와 "따로 두기"를 코드째 지운다 (띠를 띄울 일이 없어진다. 남기면 아무도 부르지 않는 상태가 남는다)
- 묶기 바탕은 `DSColor.surface` (저장소 주인이 시제품에서 나누기와 같게 골랐다. 고른 줄 바탕 `brandTint` 위에서도 캡슐이 보인다)
- 묶기 캡슐에 점선을 두지 않는다 (저장소 주인이 시제품에서 골랐다. 묶기는 두 줄 사이의 빈 칸이라 점선이 묶음 안 경계처럼 읽힌다)
- 이벤트 이름 `group_rejoined`를 `group_joined`로 바꾼다 (아직 보내는 코드가 없다. `git grep group_` 0건. 화면 이름과 맞춘다)
- 옛 "다시 합치기" 코드(`PhotoSelection.merge`, `ReviewModel.merge`, `splitOriginals`)는 이번에 지우지 않는다 (화면에서 부르지 않지만 머지된 V52 테스트가 쓴다. 범위를 묶기 규칙에 둔다. Deferred)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewOtherSentencesTests.swift` "REV-14 V53 다른 문장 펼침 → …" (새 동작: V1. 5·2를 누르면 따로 골라짐)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewBundleTests.swift` "QA6-02 가위: [3,5]를 4 뒤에서 나눔 → …" (새 동작: V1. 셋업이 `tapSentence(idx: 5)`로 [3,5]를 만든다. 자동 묶기에 기대지 않는 셋업으로)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewBundleTests.swift` "QA6-02 이웃을 고르면 띠가 사진마다 한 번 뜸. …" (새 동작: V3. 지운다)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewBundleTests.swift` "QA6-02 따로 두기: 묶음 가운데 문장이면 …" (새 동작: V3. 지운다)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewBundleTests.swift` "QA7-03 펼친 목록: 앞 문장 2를 골라 [2,4]가 되어도 …" (새 동작: V8. 셋업이 자동 묶기에 기댄다)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewRowMotionTests.swift` "REV-04 V6 ReviewView 묶음 줄에 \"나누기\" Text 1번, …" (새 동작: V6. `Text("나누기")` 대신 `Label("나누기", systemImage: "scissors")`)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewRowMotionTests.swift` "REV-04 V7 [3,5]를 4 뒤에서 나눔 → …" (새 동작: V2. 셋업이 `tapSentence(idx: 5)`로 [3,5]를 만든다)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewRowMotionTests.swift` "REV-02 V8 ReviewView에 .overlay(alignment: .bottom) 안에 mergeBanner( 1번, …" (새 동작: V3. 지운다)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewMotionDocTests.swift` "IOS-32 V13 design-system.md의 ### SelectRow부터 …" (새 동작: V9. "다시 잇기" 1번 이상을 "묶기"로)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewMotionDocTests.swift` "IOS-32 V15 open-questions.md ## 기획 절에 …" (새 동작: V10. 지운다)
- Dependencies: none

## Verify

- V1 (REV-14) 펼친 목록, 표시 {[3,4]}에서 5를 누름 → {[3,4], [5,5]} / 2를 누름 → {[2,2], [3,4]} / {[3,4], [6,7]}에서 5를 누름 → {[3,4], [5,5], [6,7]}. 대조군: {[3,4]}에서 4를 누름 → {} / 9를 누름 → {[3,4], [9,9]} (대조군만 지금도 맞음: 든 범위 빼기와 떨어진 문장 넣기는 그대로)
- V2 (REV-14, REV-04) 펼친 목록 {[3,4]}에서 5를 누름 → `pageRows`에 [3,4]와 [5,5]가 이웃으로 둘 다 골라짐, `ReviewJoin.shows` true / `join([3,4], [5,5])` → {[3,5]}, `pageRows`에 [3,5] 한 줄. 대조군: {[3,4]}에서 9를 누름 → [3,4]와 [9,9] 사이 `ReviewJoin.shows` false
- V3 (REV-14) 앱 타깃 소스(`ios/Chaekmeokja`, 주석 포함)에 `MergeNotice` 0번, `mergeNotice` 0번, `keepApart` 0번, `dismissMergeNotice` 0번, `notifiedMergePhotos` 0번, `mergeBanner` 0번, "옆 문장과 묶었어요" 0번, "따로 두기" 0번. 대조군: `ReviewView.swift`에 `model.join(` 1번
- V4 (REV-04) 앱 타깃 소스(주석 포함)에 "다시 잇기" 0번. `ReviewView.swift`에 `Label("묶기", systemImage: "link")` 1번
- V5 (REV-04) `ReviewView.swift`의 `joinButton` 함수 본문에 `.background(DSColor.surface, in: Capsule())` 1번, `dashed` 0번, `.overlay(Capsule().stroke(DSColor.brand, lineWidth: 1))` 1번. 대조군: `bundleRow` 본문에도 `.background(DSColor.surface, in: Capsule())` 1번 (대조군은 지금도 맞음)
- V6 (REV-04, REV-05) `ReviewView.swift`의 `bundleRow` 본문에 `Label("나누기", systemImage: "scissors")` 1번, `Text("나누기")` 0번. 대조군: 같은 본문에 `.scaleEffect(isSelected ? 1 : 0.6)` 1번, `dashed` 1번 이상 (대조군은 지금도 맞음: 나누기 움직임과 점선은 그대로)
- V7 (REV-04) 접힌 목록: 표시 [3,5]를 3 뒤에서 나눔 → {[3,3], [4,5]}, `ReviewJoin.shows` true / `join([3,3], [4,5])` → {[3,5]} (지금도 맞음: 접힌 목록은 이미 따로 두고 버튼으로 잇는다)
- V8 (REV-14) 다시 들어온 사진({[3,4]} 저장)의 펼친 목록에서 2를 누르고 `join([2,2], [3,4])` → [2,4] 줄 태그 "표시한 문장". 대조군: 표시 없는 8을 누름 → [8,8] 줄 태그 nil (지금도 맞음: 태그는 표시 문장이 들었는지로 정한다)
- V9 (IOS-32) `design-system.md`의 `### SelectRow`부터 다음 `### `까지에 "묶기" 1번 이상, "다시 잇기" 0번, `scissors` 1번 이상, "자동으로 묶음" 0번. 대조군: "나누기" 1번 이상 (대조군은 지금도 맞음)
- V10 (IOS-32) `docs/open-questions.md`에 "B1" 0번, "자동 묶음" 0번. 대조군: `## 기획` 절이 1개
- V11 (IOS-32) `docs/common/events.md`에 `group\_joined` 1번, `group\_rejoined` 0번, "다시 합치기" 0번. 대조군: `group\_split` 1번 (대조군은 지금도 맞음)

## Deferred

- 옛 "다시 합치기" 코드 정리: `PhotoSelection.merge`, `ReviewModel.merge`, `splitOriginals`와 이를 쓰는 머지된 `ReviewSplitTests` "REV-05 V52 …". 화면에서 부르지 않는 남은 코드다. 지우려면 V52를 함께 지우는 정리 PR.
- 3문장 이상 묶음을 나눌 때 0.2초 겹침(`2026-11-17-ios-review-motion` report Read first). intent Out of scope.
- 캔버스 `v2-ReviewSplit` 보드가 QA6 전 모양("여기서 나누기", "완료")이다. 시안 고치기는 이 폴더 밖(`docs/design/README.md` "바꿀 때").
- 큰 글자에서 아이콘이 붙은 캡슐이 44pt 칸을 넘치는지. `design-system.md` "확인 체크리스트"대로 `/build`가 눈으로 본다.
