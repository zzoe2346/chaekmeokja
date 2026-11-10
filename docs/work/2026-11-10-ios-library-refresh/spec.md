# Spec: 서재와 문장 탭 새 모양, 복습 카드 시트, 탭 바 유지

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-start-library](../2026-11-08-ios-start-library/spec.md), [2026-11-08-ios-my-sentences](../2026-11-08-ios-my-sentences/spec.md)
depends: none
roadmap: none
linear: SEO-53
screens: D-Merged, Quote-Mark(1안), Decide-Sheet, Decide-TabBar — "책먹자 서재 분위기 시안" 캔버스 https://claude.ai/artifact/8xpAtRpFEheq53GFh1Wkny (캔버스 버전 1794314624-30ba)

## Design

API 계약과 서버 코드는 바꾸지 않는다. 앱과 `DesignSystem` 패키지만 고친다. 동작 기준은 앞 폴더 그대로이고, 아래에 적은 것만 바뀐다.

### S03 서재 (IOS-19, IOS-20)

- 칸 순서: 이어서 하기(있을 때만) → 오늘의 문장 → 읽고 있는 책(빈 서재면 빈 안내) → 최근 문장 → 다 읽은 책. `LibraryModel.sections: [LibrarySection]`이 이 순서를 계산하고, 뷰는 그대로 그린다.
- 오늘의 문장 카드(`todayReview`가 있을 때):
  - 칸 이름 "오늘의 문장". 카드 배경 `DSColor.brandTint`, 모서리 20.
  - 문장은 큰따옴표로 감싼다(지금 `SentenceCard` 서재 크기 글자 규칙).
  - 아래 줄: 왼쪽 출처(`todayReviewSourceText`, 지금과 같음), 오른쪽 `chevron.right`. 상대 날짜는 뺀다(시안).
  - "다시 보기" 버튼은 없다. 카드 전체가 버튼이고 누르면 지금처럼 `openTodayReview()` → S16.
  - VoiceOver: 버튼 하나로 읽는다. 라벨 "오늘의 문장, [문장]", 힌트 "복습 카드를 열어요".
- 읽고 있는 책 (IOS-20):
  - 칸 머리 오른쪽 "모두 보기"는 `readingBookTotal`이 받은 수보다 클 때만. 누르면 지금의 `showAllReadingBooks()`이고, 받은 책은 같은 가로 줄 끝에 붙는다. 누르는 영역은 44pt 이상.
  - 책 하나: 색 표지(가로 92, 세로 132, 왼쪽 모서리 5, 오른쪽 9) 안에 흰 제목(굵게, 최대 4줄), 표지 아래 "문장 N". 누르면 지금처럼 S15.
  - 표지에 저자는 넣지 않는다. `GET /library`의 `readingBooks`에 저자가 없다.
  - 가로 `ScrollView`로 넘긴다. 손쉬운 사용 글자 크기(`dynamicTypeSize.isAccessibilitySize`)에서는 가로 줄 대신 지금의 세로 줄(제목, "문장 N개", `chevron.right`)로 그린다.
- 표지 색 `BookCoverPalette` (DesignSystem):
  - 색 6개. 시안의 `#2f6b4f`, `#3b4a6b`, `#7a4b3a`, `#5b5f3a`에 둘을 더한다. `Colors.xcassets`에 라이트, 다크, 대비 증가 변형을 둔다. 흰 글자와의 대비는 모든 변형에서 4.5:1 이상.
  - 고르기: 책 ID의 UTF-8 바이트로 FNV-1a 32비트 값을 구하고 6으로 나눈 나머지. Swift `hashValue`는 실행마다 바뀌어 쓰지 않는다.
- 최근 문장: 줄 앞 색 막대 없이 문장만, 최대 2줄(지금과 같음). 칸 이름 "최근 문장".
- 다 읽은 책, 독서 시작 버튼, 오프라인 띠, 불러오기 상태는 지금 그대로.

### S12 내 문장 (IOS-21)

- `List`의 줄 대신 카드 모양으로 그린다: 흰 배경, 모서리 16, 카드 사이 10. 검색 칸, 머리 줄(개수와 책 칩), 다음 쪽, 당겨서 새로 고침, 빈 상태, 불러오지 못함은 그대로.
- 카드: 문장(`SentenceText`, 최대 4줄), 아래 한 줄 `Row.footerText`. 큰 장식 따옴표, 색 막대는 없다.
- `footerText` = 출처가 있으면 "[source], [savedText]", 없으면 "[savedText]". `source`는 MY-01 그대로("[책 제목], 132쪽", 쪽수가 없으면 제목만).

### S16 복습 카드 (IOS-22)

- `MainTabView`가 `fullScreenCover(item:)` 대신 `sheet(item:)`로 띄운다. `presentationDetents([.large])`, `presentationDragIndicator(.visible)`.
- 머리 `ReviewCardModel.header` = "오늘의 문장".
- X(`cancellationAction`)와 아래 "확인"을 둘 다 둔다. 셋(X, 확인, 아래로 밀기) 모두 `closeReviewCard()`: 카드 닫힘, 서재 탭.
- 아래로 밀기는 지금의 `reviewCardBinding` setter를 그대로 쓴다. 테스트할 수 있게 `MainTabView.reviewCardBinding(_ appModel:)`로 꺼낸다.
- 카드 안 S13 이동, 다른 카드로 바꾸기, 로그아웃 때 닫기는 지금 그대로.

### 탭 바 (IOS-23)

- `.toolbar(.hidden, for: .tabBar)`를 지운다: `SettingsView`, `DeleteReasonView`, `BookDetailView`(문장 모두 보기, 해보기 모두 보기 두 곳).
- 독서 세션(`fullScreenCover(item: sessionBinding)`), 되짚어 보기 안 화면, 사진 보기(`fullScreenCover`)는 그대로 둔다.
- 탭 바에 가리지 않게 목록은 시스템 안전 영역을 따른다. 따로 여백을 박지 않는다.

### 문서 같이 고치기

- `docs/common/screens.md`: S03 화면 표 칸 순서와 이름("오늘의 문장", "최근 문장"), S16 "큰 시트", 화면 이동 그림의 `S03 -->|오늘의 복습 문장| S16`을 `오늘의 문장`으로, 시안 표에 위 보드 4개 줄.
- 머리말의 "독서 세션 화면(S05~S11)은 탭을 숨긴 전체 화면" 문장은 그대로 맞다.

## Decisions

- 칸 순서에서 "이어서 하기"를 오늘의 문장 위에 둔다 (끝내지 않은 일이라 먼저 보여야 함. 시안 D에는 이어서 하기가 없는 상태만 그렸다)
- 오늘의 문장 카드에서 상대 날짜를 뺀다 (시안 D. 날짜는 S16에 "N일 전에 먹음"으로 있다)
- 표지에 저자를 넣지 않는다 (서재 응답에 저자가 없고 API를 바꾸지 않는다. 시안의 "[저자]"는 자리표시)
- 표지 색은 책 ID의 FNV-1a 값으로 고른다 (실행과 기기가 바뀌어도 같은 색. `hashValue`는 실행마다 바뀜)
- 표지 색 6개를 앱 asset으로 두고 라이트, 다크, 대비 증가 변형을 둔다 (HIG Color: 직접 만든 색은 세 변형을 둔다)
- 손쉬운 사용 글자 크기에서 표지 대신 세로 줄 (고정 크기 표지 안에서 큰 제목이 잘림. HIG Layout: 큰 글자에 맞게 배치를 바꾼다. `SummaryView`의 `AnyLayout`과 같은 방식)
- 문장 탭 출처 줄에 쪽수를 남긴다 (MY-01 동작. 고른 1안 시안에 쪽수가 없던 것은 예시 데이터)
- S16 시트는 `.large` 하나만 (문장이 길면 스크롤. 중간 높이는 연관 문장이 잘림)
- 복습 카드 X와 확인을 둘 다 둔다. 사람이 정함(2026-11-10 대화)
- 설정의 "복습 알림" 이름과 서버 푸시 문구는 그대로 (intent Out of scope)
- 시안 보드는 "작업 중" 캔버스로 옮기지 않고 분위기 시안 캔버스를 가리킨다 (`docs/design/README.md`는 "작업 중" 페이지를 기준으로 둔다. 옮기기는 Deferred)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewCardTests.swift` "RVW-03 V39 openReviewCard(hl_1, rv_1) → …" (머리 "오늘의 복습" → "오늘의 문장", 새 동작: V9)
- Dependencies: none

<!-- 읽음: docs/common/screens.md (S03·S12·S16 정의, 시안 표) -->
<!-- 읽음: docs/design/README.md (시안 버전 적는 법) -->
<!-- 읽음: docs/work/2026-11-08-ios-start-library/spec.md (S03 칸 정의, V19·V35) -->
<!-- 읽음: docs/work/2026-11-08-ios-my-sentences/spec.md (S12 줄, S16, V39~V48·V65) -->
<!-- 읽음: docs/work/2026-11-09-ios-actions-books/spec.md, 2026-11-09-ios-settings/spec.md (탭 바 숨김 결정) -->
<!-- 읽음: ios/Chaekmeokja/Features/{Library,MySentences,ReviewCard,MainTabs,BookDetail,Settings}/*.swift (지금 모양) -->

## Verify

- 서재 (IOS-19)
  - V1 (IOS-19) `pending` 1개, `todayReview`, `readingBooks` 2권, `recentHighlights` 1개, `finishedBookCount` 1 → `sections` = [이어서 하기, 오늘의 문장, 읽고 있는 책, 최근 문장, 다 읽은 책] / `pending` [] → 오늘의 문장이 첫 칸 / `todayReview` null → 오늘의 문장 칸 없음, 읽고 있는 책이 첫 칸
  - V2 (IOS-19) `readingBookTotal` 0, `todayReview` 있음 → `sections` = [오늘의 문장, 빈 서재, …]. 대조군: `todayReview` null → [빈 서재, …]
  - V3 (IOS-19) 오늘의 문장 카드 누름 → `reviewCard`의 `highlightId`가 `todayReview.highlight.id`, `reviewId`가 `todayReview.reviewId` (RVW-04 V44와 같은 결과)
  - V4 (IOS-19) 오늘의 문장 칸 제목 "오늘의 문장", 카드 문장 "“작은 습관이 큰 차이를 만든다”", 출처 "[책 제목] 132쪽" / page null → "[책 제목]"
- 표지 (IOS-20)
  - V5 (IOS-20) `BookCoverPalette.index(for:)`: "bk_1" → 4, "bk_2" → 5, "bk_3" → 0, "bk_4" → 1. 같은 ID를 두 번 → 같은 값
  - V6 (IOS-20) 팔레트 6색 모두 라이트, 다크, 대비 증가(라이트·다크) 변형에서 흰색과의 대비 ≥ 4.5 (WCAG 상대 휘도 계산). 대조군: `#8e8e93` → 4.5 미만으로 실패하는지 계산 함수 확인
  - V7 (IOS-20) `readingBookTotal` 3, 받은 2권 → "모두 보기" 보임, 누름 → `GET /books?status=reading` 끝까지, 표지 3개, `highlightCount` 4인 책의 캡션 "문장 4" / `readingBookTotal` 2 → "모두 보기" 없음
  - V8 (IOS-20) `coverLayout(isAccessibilitySize: false)` → `.carousel` / `true` → `.list`
- 문장 탭 (IOS-21)
  - V10 (IOS-21) 줄 `source` "아주 작은 습관의 힘, 132쪽", 고정 시계 2026-11-08 10:00 Asia/Seoul, `savedAt` 2026-11-05 → `footerText` "아주 작은 습관의 힘, 132쪽, 3일 전" / page null → "아주 작은 습관의 힘, 3일 전" / book null → "3일 전"
  - V11 (IOS-21) 카드로 바꾼 뒤에도 MY-01 V1, MY-02 검색, 다음 쪽 테스트가 그대로 통과 (`MySentencesListTests` 전체)
- 복습 카드 시트 (IOS-22)
  - V9 (IOS-22) `openReviewCard(hl_1, rv_1)` → `header` "오늘의 문장". 대조군: 문장은 여전히 큰따옴표로 감쌈
  - V12 (IOS-22) 카드가 떠 있음 → `reviewCardBinding` set nil(아래로 밀기) → `reviewCard` nil, `selectedTab` 서재 / X(`model.close()`) → 같음 / "확인" → 같음. 대조군: 문장 탭에서 연 카드를 밀어 닫음 → `selectedTab` 서재
  - V13 (IOS-22) 시트 안에서 연관 문장 누름 → 카드 안 스택에 S13, 시트 그대로 (RVW-03 V42 그대로 통과)
  - V14 (IOS-22, 위험: 권한) 시트가 떠 있는 `.main`에서 `AuthEvent.loggedOut` → `reviewCard` nil (RVW-03 V65 그대로 통과). 대조군: `loggedOut` 없이 → 카드 그대로
- 탭 바 (IOS-23)
  - V16 (IOS-19, IOS-21) 검사: `git grep -n '"다시 보기"' -- ios/Chaekmeokja/Features/Library` → 0줄, `git grep -n '"“"' -- ios/Chaekmeokja/Features/MySentences` → 0줄. 대조군: 카드 전체 누름은 V3
  - V15 (IOS-23) 검사: `git grep -n "toolbar(.hidden, for: .tabBar)" -- ios/Chaekmeokja` → 0줄. 대조군: `git grep -n "fullScreenCover(item: sessionBinding)" -- ios/Chaekmeokja` → 1줄
- 기기에서 볼 것 (테스트 아님, `/ship` 보고에 적음)
  - 라이트, 다크, 대비 증가, 가장 큰 글자에서 서재와 문장 탭이 시안처럼 보이는지
  - 색 막대가 서재, 문장 탭 어디에도 없는지. "모두 보기" 누르는 영역이 44pt 이상인지
  - VoiceOver가 오늘의 문장 카드를 버튼 하나로 읽는지
  - 시트를 밀어 닫을 때 서재 탭으로 가는지, 탭 바가 S15·S17에서 보이고 목록 끝을 가리지 않는지

## Deferred

- 시안 보드를 "작업 중" 캔버스로 `v2-` 이름으로 옮기기 (사람이 캔버스를 정리할 때)
- 표지 색 6개 중 시안에 없는 2개의 값 (구현 때 대비 4.5 이상인 차분한 색으로 고르고 report.md에 적음)
- 읽는 책 표지에 저자 넣기 (`GET /library` `readingBooks`에 `author`를 더하는 서버 일)
