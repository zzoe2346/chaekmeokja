# Spec: 서재 이어서 하기 칩을 할 일 문구로

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-start-library](../2026-11-08-ios-start-library/spec.md)
depends: 2026-11-19-ios-library-first-book (같은 `LibraryModel.swift`·`LibraryView.swift`를 고치는 중이라 그 뒤에 쌓는다)
roadmap: none
linear: SEO-113
screens: `A.dc.html` ([이어서 하기 칩 시안](https://claude.ai/artifact/FMffCWNebkVnH7nYvCWBaZ), 버전 1795018517-f4af). 시안의 "1장 보기"·"2장 더 보기"는 모두 "N장 보기"로 맞춘다

## Design

API와 데이터는 바꾸지 않는다. 앱만 고친다.

| `type` | 값 | 칩 (지금) | 칩 (바뀐 뒤) |
| --- | --- | --- | --- |
| `review` | `remainingPhotoCount` N ≥ 1 | "N장 남음" | "N장 보기" |
| `review` | `remainingPhotoCount` 0 | "0장 남음" | "마치기만 남음" |
| `action` | `suggestionCount` N | "제안 N개" | 그대로 |

- `remainingPhotoCount`는 앱이 사진을 떠날 때마다 보내는 임시 저장이 없는 사진 수다(D06, `2026-11-05-review-look-back` PUT). 그래서 "N장 보기"는 아직 넘겨 보지 않은 사진 수와 맞다.
- 고칠 곳:
  - `ios/Chaekmeokja/Features/Library/LibraryModel.swift` `chipText(for:)`
  - `ios/Packages/DesignSystem/Sources/DesignSystem/Gallery/ComponentGallery.swift` StatusChip 예시 "1장 남음" → "1장 보기"
  - `docs/design/design-system.md` "화면 표기"의 칩 예시와 StatusChip 절의 "1장 남음" → "1장 보기"
  - `docs/common/screens.md` 시안 표의 S03 줄 아래에 "S03 서재 | 이어서 하기 칩 문구 | `A.dc.html` (이어서 하기 칩 시안 캔버스) | 이 폴더 LIB-09" 한 줄
- 이미 나간 앱: 문구만 바뀌므로 깨지는 것이 없다.

## Decisions

- 사진이 1장뿐이거나 하나도 안 봤어도 "N장 보기"로 통일한다. "더"를 붙여 나누면 `photoCount`를 읽어야 하는데 뜻 차이가 작다 (사람이 정함, intent Q1)
- `remainingPhotoCount`가 `nil`이면 지금처럼 0으로 보고 "마치기만 남음"을 쓴다. 서버 `PendingReview`는 이 값을 `int`로 늘 보내 `nil`은 생기지 않는다 (지금 동작 유지)
- D06(값의 정의)은 그대로 둔다. 바뀌는 것은 화면 문구뿐이다 (ADR·결정 표를 고칠 일 없음)
- 머지된 `2026-11-08-ios-start-library` spec의 V20은 고치지 않는다. 칩 문구의 기준은 이 폴더가 된다 (`docs/CLAUDE.md` "한 사실은 한 곳에": 가장 최근 작업 폴더)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/LibraryModelTests.swift` "LIB-01 V20 pending review remainingPhotoCount 1 → 칩 \"1장 남음\" …" (새 동작: V1)
- Dependencies: none

<!-- 읽음: docs/work/2026-11-05-review-look-back/spec.md (임시 저장 시점), ios/Packages/APIClient/Sources/APIClient/Features/LibraryAPI.swift (Pending 칸), ios/ChaekmeokjaTests/LibraryModelTests.swift (V20 테스트), docs/common/screens.md 시안 절 -->

## Verify

- V1 (LIB-09) `pending` review `remainingPhotoCount` 2 → 칩 "2장 보기" / 1 → "1장 보기"
- V2 (LIB-09) `pending` review `remainingPhotoCount` 0 → 칩 "마치기만 남음". 대조군: 1 → "1장 보기"(0만 바뀐다)
- V3 (LIB-09) `pending` review `remainingPhotoCount` nil → 칩 "마치기만 남음"
- V4 (LIB-09) `pending` action `suggestionCount` 3 → 칩 "제안 3개" (지금도 맞음: 해보기 칩은 바꾸지 않음)
- V5 (LIB-09) `LibraryModel.swift`, `ComponentGallery.swift`, `docs/design/design-system.md`, `ios/ChaekmeokjaTests/LibraryModelTests.swift`에 "장 남음" 0번. `ComponentGallery.swift`·`design-system.md`에 "1장 보기" 각 1번 이상, `LibraryModel.swift`에 "장 보기"와 "마치기만 남음" 각 1번
- V6 (LIB-09) `docs/common/screens.md` 시안 표에 "이어서 하기 칩 문구"와 "LIB-09"가 든 줄이 1개이고, S03 `v2-Main` 줄 바로 아래에 있다

## Deferred

- 큰 글자(AX)에서 "마치기만 남음" 칩이 한 줄로 끝나는지: 자동 테스트 없음. report.md에 사람이 시뮬레이터로 볼 것으로 남긴다 (intent Done when 주석)
- 다 봤지만 안 마친 세션을 자동으로 마치거나 목록에서 빼기: Out of scope
