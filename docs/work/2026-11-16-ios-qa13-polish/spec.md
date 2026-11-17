# Spec: 화면 문구와 배치 다듬기 (QA13 낮음 11개, 보통 6개)

intent: [intent.md](intent.md) · previous: 2026-11-13-ios-copy-tidy, 2026-11-13-ios-edit-flow, 2026-11-09-ios-settings, 2026-11-08-ios-my-sentences, 2026-11-09-ios-actions-books, 2026-11-10-ios-library-refresh, 2026-11-10-ios-action-summary, 2026-11-09-ios-reading-session
depends: none
roadmap: none
linear: SEO-101
screens: none (시안 없음. 보고서 캔버스 https://claude.ai/artifact/HsFJ2rDEkojs3H9jvq2iwu 보드 `Unify`, `Low`, `Medium`, `EmptyStates`(10은 A안), 캔버스 버전 1794828194-38d5)

## Design

API 모양은 바꾸지 않는다. 서버는 설정 값 두 개만 바뀐다(18). `/app-config` `policies`의 키는 그대로라 이미 나간 앱이 깨지지 않는다(나간 앱도 없다).

### 정책 값 (18)

| 정책 | 값 | 설정 키 | 앱 설정 |
| --- | --- | --- | --- |
| P-REV-04 (바뀜) 직접 입력 길이 | 1~1000자, 사진당 10개까지 | `chaekmeokja.policies.manual-text-max-length` 500 → 1000 | `manualTextMaxLength` |
| MY-05 (바뀜) 고친 문장 길이 | 1~1000자 | `chaekmeokja.policies.highlight-edit-max-length` 2000 → 1000 | `highlightEditMaxLength` |

- 앱은 두 값을 이미 `/app-config`에서 읽는다(`ReviewModel.swift:693`, `HighlightDetailView.swift:54`). 앱 코드는 바꾸지 않는다.
- DB 칼럼은 `text`이고 CHECK가 없다(`V9__review.sql`). 마이그레이션 없음. 이미 1000자가 넘는 문장은 그대로 남고, 고칠 때 1000자 안으로 줄여야 저장된다.
- `conventions.md` "앱 설정" 예시의 두 값도 1000으로.

### 화면별 (iOS)

| 항목 | 고칠 곳 | 바꿀 모습 |
| --- | --- | --- |
| 07 | `SettingsView`(:80, :81, :103), `SettingsModel.permissionBannerText` | "복습 알림 받기" → "오늘의 문장 알림 받기", 칸 머리 "복습 알림" → "오늘의 문장 알림", 권한 띠 "…오늘의 문장 알림을 보낼 수 없어요". `screens.md` S17 줄도 |
| 08 | `HighlightDetailModel.dateLine`(S13), `ReviewCardModel`(S16 출처·`eatenLine`), `MySentencesView` 줄(S12), `ActionDetailModel` 출처 카드(S18), 서재 오늘의 문장 카드(`LibraryModel`) | 출처 "책 제목, N쪽"(쪽 없으면 책 제목), 날짜는 같은 줄 오른쪽. S13 날짜는 절대("10월 24일", 해가 다르면 연도), S16·S12는 상대(`RelativeDay`: "오늘", "어제", "3일 전", "11월 1일"). "먹음" 없음. S13은 출처 줄에 책 제목을 더한다 |
| 09 | 서재 다 읽은 책(`DisclosureGroup`), `ActionListView` 해본 것, `BookPickerSheet` 다 읽은 책, `LibraryModel.allReadingBooksText`, `BookDetailModel` 기록, `ReviewView:258` | 섹션 머리 오른쪽 `chevron.down`(접힘)/`chevron.up`(펼침) 하나. 서재 다 읽은 책은 시스템 `DisclosureGroup`(`chevron.right`) 대신 다른 둘과 같은 머리 버튼. 펼침 문구 "N권 더 보기"(서재 읽는 책, N = 전체 − 받은 수), "기록 N개 더 보기"(그대로), "이 페이지의 다른 문장 N개 더 보기". 펼친 뒤 셋 모두 "접기" 버튼 |
| 10 | `LibraryView` 빈 상태(:231), `MySentencesView`, `ActionListView` | 세 탭 빈 상태는 `ContentUnavailableView` 같은 틀(그림, 제목, 한 줄, 다음 할 일 하나)을 카드 없이 가운데. 서재는 흰 카드를 빼고 다음 할 일은 떠 있는 "독서 시작"(본문에 버튼 없음). 내 문장·해보기는 `dsSecondary` "서재로 가기". 내 문장 0개(검색어·책 거르기 없이)면 `.searchable`, 정렬 줄, "모든 책"을 그리지 않는다. 해보기 탭 제목에 서재·내 문장과 같은 방식의 그림. 문구는 지금 그대로 |
| 11 | `BookDetailView` 해보기 칸(S15) | 줄 = `DSCheckMark`(해본 것은 채운 원, 보기 전용) + 문구. "해본 것" 글자 줄과 출처 줄은 없음. 줄을 누르면 S18(지금 그대로) |
| 12 | `BookAddView` | 아래 버튼 "추가하고 독서 시작". 제목·저자 `TextField`에 `.autocorrectionDisabled()`. 열면 `@FocusState`로 제목 칸에 커서. X(`role: .close`)는 그대로 |
| 13 | `ReviewModel.nextButtonText` | 사진 없음 "마치기"(그대로), 중간 "다음 사진", 마지막 "마치기" |
| 14 | `MySentencesView` 정렬 줄, `ActionListView` 메타 줄(S14) | `ViewThatFits(in: .horizontal)`로 한 줄 → 안 들어가면 위아래(`VStack`). `isAccessibilitySize`로 가르지 않는다(XXXL은 접근성 크기가 아님) |
| 15 | `ActionSuggestModel.title`, 실패 상태 | 제목 상수 "이번 독서 문장으로 해볼 만한 것". 제안을 만들지 못한 상태(`.unavailable` 등 제안 0개로 끝난 상태)의 제목 "제안을 만들지 못했어요". X와 "건너뛰기" 그대로. `design-system.md` 문구 표 "해보기 제안" 줄도 |
| 17 | `ReadingView`, 첫 사진 표시 값 | 기기 `UserDefaults` 키 하나(`FirstPhotoStore`, 앱 타깃). 촬영 확인 뒤 사진이 업로드 큐에 들어가면 켠다. 꺼져 있으면 `ReadingView` 타이머 아래에 팁 카드(`brand-tint` 면, `camera` 그림, 굵은 첫 줄 + 둘째 줄). 로그아웃·계정 지우기에 지우지 않는다 |
| 19 | `DeleteReasonView`, `AccountDeleteModel.confirmBody` | "취소"는 툴바 `.cancellationAction`, "계속"은 `safeAreaBar(edge: .bottom)` 안 `dsPrimary(fullWidth: true)`. 본문 안내 아래에 "바로 로그인이 끊기고, 7일 안에 모든 기록이 지워져요". 알림 제목 "계정을 지울까요?", 본문 "되돌릴 수 없어요", 버튼 "취소"(cancel)·"지우기"(destructive) |
| 20 | `SettingsView:160` | `.tint(DSColor.brand)`를 목록 전체가 아니라 토글이 있는 칸들을 묶은 곳에 한 번. 알림(`.alert`, `confirmationDialog`)에는 닿지 않는다 |
| 21 | `ReviewCardView` 연관 문장(:69~80) | 문장 아래 "책 제목, N쪽" 줄(`caption`, `ink-tertiary`)과 줄 끝 `chevron.right`. 값은 이미 받는 similar 응답에 있다 |
| 22 | `Camera.configure()`, `CaptureModel`, `CaptureView` | `configure()`가 입력·출력을 붙이지 못하면 실패를 알린다. `CaptureModel` 상태 `cameraUnavailable`. `CaptureView`는 `denied`와 같은 틀에 "카메라를 켤 수 없어요", `dsPrimary` "다시 해 보기"(다시 설정), "닫기". 권한 거절은 지금 `denied` 그대로 |
| 23 | `SettingsView` 목록 | 목록 아래 여백을 탭 바만큼(`.contentMargins(.bottom, …, for: .scrollContent)` 또는 안전 영역을 따르는 방식). 큰 글자에서도 버전 줄이 다 보임 |

### 문서 (같이 고침)

- `design-system.md`
  - 06: "말투" 표 아래에 한 줄. "먹은"은 순간 문구(위 표의 독서 시작, 처리 중, 독서 끝, 복습 알림 문구)에만, 기능 이름·목록·확인·출처는 "남긴".
  - 08: "화면 표기"에 출처 줄 규칙("책 제목, N쪽", 날짜는 같은 줄 오른쪽, 날짜 표기는 화면마다 하나). SentenceCard(:234)의 "[책 제목] 132쪽" / "3일 전에 먹음"을 "[책 제목], 132쪽" / 오른쪽 "3일 전"으로.
  - 09: "같은 뜻 같은 말"(:181)의 "접힌 글을 펴는 버튼은 모두 보기"에 "그 자리 목록 펼침은 N개 더 보기, 펼친 뒤 접기, 섹션 화살표 ⌄/⌃"를 더함. "모두 보기"는 글 펴기와 다른 화면으로 가기에만.
  - 10: 빈 상태 틀(그림, 제목, 한 줄, 다음 할 일 하나, 카드 없음, 0개면 도구 숨김).
  - 15: 문구 표 "해보기 제안" 줄을 "이번 독서 문장으로 해볼 만한 것"으로.
- `screens.md` S17 줄: "복습 알림" → "오늘의 문장 알림".
- `conventions.md` "앱 설정" 예시: `manualTextMaxLength` 1000, `highlightEditMaxLength` 1000.

## Decisions

- 19의 "7일"은 문구에 그대로 쓴다. 정책 숫자는 `/app-config`로 받는다는 규칙(루트 `CLAUDE.md`)의 예외다. 조절하는 값이 아니라 처리방침(`docs/legal/privacy.md:24`)의 약속이고, App Store 5.1.1(v)가 바로 지우지 않으면 걸리는 시간을 알리라고 한다. 버린 것: `/app-config` `policies`에 더하기(계약이 늘고 바꿀 일이 드묾), 처리방침 링크로 숫자 빼기(한 번 더 눌러야 보임), 기간 빼기(심사 거절 위험) (위험: 정책 숫자 규칙 예외)
- 18은 1000자 하나로. 이미 1000자가 넘는 문장은 남기고 고칠 때만 막는다. 버린 것: 2000으로 통일(한 쪽 넘는 문장을 받음) (사람, 결정 노트 QA13-18)
- 20은 `.tint(DSColor.brand)`를 한 곳에 둔다. 머지된 `QA10SourceTests` "SET-01 QA10-08"이 `SettingsView.swift`에서 1번을 센다. 토글마다 붙이면 그 테스트와 부딪힌다
- 08의 날짜 표기는 화면마다 지금 것을 그대로 둔다(S13 절대, S16·S12 상대). 한 화면 안에서는 하나다. 서재 오늘의 문장 카드도 SentenceCard 규칙을 따라 쉼표를 넣는다 (design-system.md :234가 같은 카드 규칙이라)
- 09의 서재 다 읽은 책은 시스템 `DisclosureGroup`을 버리고 머리 버튼으로 바꾼다. 시스템 모양(`chevron.right` 회전)이 다른 두 곳과 달라서다
- 10의 "0개"는 검색어와 책 거르기가 없을 때만이다. 검색 결과 0개는 지금 "찾지 못함" 안내와 도구를 그대로 둔다
- 13은 숫자를 뺀다. 남길 문장은 사진마다 체크로 이미 보인다 (사람, 결정 노트 QA13-13)
- 17의 표시는 기기에만 둔다. 같은 기기에서 다른 계정으로 바꿔도 다시 보이지 않는다. 계정 단위는 API가 바뀌어 하지 않는다 (사람, 결정 노트 QA13-17)
- 17의 표시는 "사진이 큐에 들어감"에 켠다. 찍고 다시 찍기만 하고 버린 사진은 세지 않는다
- 22는 실패와 중단을 나누지 않고 "설정 실패"만 다룬다. 원인 문구는 쓰지 않는다 (사람, 결정 노트 QA13-22)
- 12의 "추가하고 독서 시작"은 늘 쓴다. 시트는 두 곳 모두 `.addAndStart`로 열린다(`LibraryModel.swift:332`, `:397`). `.add` 방식은 남겨 둔다
- 06은 문서 한 줄만 더한다. 08·15로 화면 문구는 이미 맞는다 (사람, 결정 노트 QA13-06 A안)
- 로그·이벤트에 문장 본문을 남기는 곳이 없다. 21은 이미 받은 값을 화면에만 그린다 (위험: 데이터노출, 묻지 않음)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/SettingsPermissionTests.swift` "SET-01 V7 notDetermined에서 거절 / denied에서 켬 → 토글 끔, 권한 띠, …" (새 동작: V1)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/HighlightDetailTests.swift` "MY-03 V15 S12 줄 누름 → … \"132쪽, 10월 24일에 먹음\" …" (새 동작: V4)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/HighlightPageDeleteTests.swift` "MY-05 V33 132 → 200으로 저장 → …"와 "MY-05 V34 …" 중 `dateLine`의 "먹음"을 보는 단언 (새 동작: V4)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewCardTests.swift` "RVW-03 V40 먹은 날: 같은 날 → \"오늘 먹음\", …" (새 동작: V5)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ActionDetailTests.swift` "MY-07 V14 todo 상세 → … \"[책 제목] 132쪽\" …"과 `:127`의 "데미안 7쪽" 단언 (새 동작: V7)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/LibraryTodayCardTests.swift` "IOS-19 V4 오늘의 문장 카드 제목, 따옴표 문장, 출처 / page null → 책 제목만" (새 동작: V8)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/BookListTests.swift` "LIB-01 V23 readingBooks 20권, readingBookTotal 25 → \"읽는 책 25권 모두 보기\", …" (새 동작: V10)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CountsAndLinesSourceTests.swift` "REV-14 V6 ReviewView.swift에 이 페이지의 다른 문장 N개 보기 1번, …" (새 동작: V12)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewCompleteTests.swift` "REV-12 V58 마지막 사진에서 마치기 → …"의 `nextButtonText` 단언(:44, :47) (새 동작: V20)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewEmptyStateTests.swift` "QA4-03 서버 사진이 모두 registered, …"의 대조군 "0개 남기고 마치기"(:42) (새 동작: V20)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/reviewlookback/Rev10ManualTextsTest.java` "REV-10 P-REV-04 V15 manualTexts 500자 → 200 / 501자·빈 문자열 → 422 …" (새 동작: V27)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewBundleTests.swift`의 `nextButtonText` "1개 남기고 다음 사진"·"2개 남기고 다음 사진" 단언(:40, :51) (새 동작: V20)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ReviewManualInputTests.swift` "REV-10 V54 직접 입력 …"의 "0개 남기고 다음 사진" 단언(:31) (새 동작: V20)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/MySentenceCardTests.swift`의 `footerText` "아주 작은 습관의 힘, 1쪽, 오늘" 꼴 단언(:57, :58, :68). S12 줄은 출처와 날짜를 따로 그려 날짜를 오른쪽에 두므로 `footerText` 한 문자열을 출처·날짜 두 값으로 나눈다 (새 동작: V6)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/highlightmysentences/My05EditTest.java` "MY-05 V36 …"의 2000자 저장 200 단언(:232, :240) (새 동작: V28)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/highlightmysentences/My05EditAppConfigTest.java` "MY-05 V61 GET /app-config의 highlightEditMaxLength가 설정…"의 2000 단언(:29) (새 동작: V29)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/reminderdailyreview/Rvw01PushBodyLengthTest.java` "RVW-01 P-RVW-06 V34 … 2000자 → 앞 150자 + …" 의 2000자 PATCH를 1000자로 (새 동작: V28)
- Dependencies: none

<!-- 읽음: 결정 노트 qa13-low-decisions.md (17개 항목 결정) -->
<!-- 읽음: 캔버스 Unify·Low·Medium·EmptyStates 보드 (지금 모습과 A안) -->
<!-- 읽음: docs/design/design-system.md :150~240 (말투 표, 같은 뜻 같은 말, 화면 표기, SentenceCard) -->
<!-- 읽음: server application.yml, conventions.md 앱 설정, review-look-back spec P-REV-04, highlight-my-sentences spec MY-05 (18) -->
<!-- 읽음: ios/ChaekmeokjaTests QA10SourceTests (tint 1번 세기), git grep으로 위 충돌 테스트 -->
<!-- 읽음: App Store 5.1.1(v) 지원 문서 (19 "7일") -->

## Verify

- V1 (SET-01) `SettingsView.swift`·`SettingsModel.swift` 소스(주석 줄 뺌)에 "복습 알림" 0번, "오늘의 문장 알림 받기" 1번 이상, "오늘의 문장 알림" 칸 머리 1번 / 권한이 꺼진 채 켬 → 권한 띠 "기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요". 대조군: `Chaekmeokja/` 전체 화면 문구에 "복습 알림" 0번
- V2 (SET-01) 로그아웃 확인과 계정 지우기 확인이 있는 `SettingsView.swift`에 `.tint(DSColor.brand)` 1번, 그 tint가 `List` 전체가 아니라 토글 칸에 걸림(소스에서 `.tint(DSColor.brand)` 다음 닫는 범위에 `.alert(` 0번) (지금도 맞음: 1번 세기는 QA10-08 그대로)
- V3 (SET-01) 설정 목록에 아래 여백(`contentMargins(.bottom` 또는 `safeAreaPadding(.bottom`) 1번 이상
- V4 (MY-03) 상세 page 132, savedAt 10월 24일(올해) → 출처 줄 "책 제목, 132쪽", 날짜 "10월 24일" / page null → "책 제목", "10월 24일" / 작년 → "2025년 12월 31일". 대조군: 어느 문자열에도 "먹음" 0번
- V5 (IOS-22) 복습 카드 문장 page 132, 같은 날 → 출처 "책 제목, 132쪽", 날짜 "오늘" / 하루 전 → "어제" / 3일 전 → "3일 전" / 2025-12-31 → "2025년 12월 31일". 대조군: "먹음" 0번
- V6 (MY-01) S12 줄 page 1, 오늘 → 출처 "아주 작은 습관의 힘, 1쪽", 날짜 "오늘"이 두 값으로 나뉨(한 문자열 `footerText`에 날짜가 붙지 않음) / 소스: 두 값이 같은 `HStack`에 있고 날짜가 오른쪽(사이에 `Spacer`). 대조군: page null → 출처 "아주 작은 습관의 힘"
- V7 (MY-07) S18 출처 카드 page 132 → "아주 작은 습관의 힘, 132쪽" / page null → "아주 작은 습관의 힘"
- V8 (IOS-19) 서재 오늘의 문장 카드 page 132 → 출처 "[책 제목], 132쪽" / page null → 책 제목만
- V9 (LIB-01, MY-06, SES-01) 소스: `LibraryView.swift`에 `DisclosureGroup(` 0번, 서재·`ActionListView.swift`·`BookPickerSheet.swift` 섹션 머리가 `chevron.up`/`chevron.down`을 펼침 상태로 고름(각 파일에 `"chevron.up" : "chevron.down"` 1번 이상) / 서재 다 읽은 책 머리 누르기 → 펼침 상태 true, 다시 → false
- V10 (LIB-01) readingBooks 20권, readingBookTotal 25 → "5권 더 보기", 누르면 `GET /books?status=reading`을 끝까지 받고 펼침 / 펼친 뒤 "접기" → 다시 20권만, `GET /books` 추가 0번 / readingBookTotal 20 → 버튼 없음
- V11 (LIB-04) 기록 5개(3개 보임) → "기록 2개 더 보기" / 펼친 뒤 "접기" → 3개 (지금도 맞음: "기록 N개 더 보기"는 QA10-10, "접기"만 새로)
- V12 (REV-14) `ReviewView.swift`에 "이 페이지의 다른 문장 \\(…)개 더 보기" 1번, "개 보기\")" 꼴의 "더" 없는 문구 0번, "접기" 1번
- V13 (MY-01) 문장 0개, 검색어 없음, 책 거르기 없음 → 빈 상태 표시, 검색·정렬 줄·"모든 책"을 그리지 않음(모델 `showsTools` false) / 문장 0개지만 검색어 있음 → `showsTools` true, 찾지 못함 안내 / 1개 → `showsTools` true
- V14 (MY-01, MY-06, LIB-01) 소스: 세 빈 상태가 카드 배경(`DSColor.surface`·`rect(cornerRadius`) 없이 그려짐, 내 문장·해보기 빈 상태에 `dsSecondary` "서재로 가기" 1번씩, 서재 빈 상태 본문에 버튼 0번. 문구 "아직 읽는 책이 없어요", "아직 남긴 문장이 없어요", "아직 해볼 것이 없어요" 각 1번 (지금도 맞음: 문구 그대로)
- V15 (MY-06) 해보기 탭 제목에 그림: `ActionListView.swift`에 서재·내 문장과 같은 제목 그림 방식 1번(빈 상태와 불러오는 중에도 같은 뷰 위)
- V16 (LIB-04) S15 해보기 줄 소스: `DSCheckMark(` 1번 이상, "해본 것" 글자 줄 0번, 출처 줄 0번 / 해본 것 줄 → 체크 켜짐, 해볼 것 → 꺼짐 / 원을 눌러도 상태 PATCH 0번, 줄 누르기 → S18 경로 1개
- V17 (LIB-03) `BookAddView.swift`에 "추가하고 독서 시작" 1번, `Button("추가")` 0번, `.autocorrectionDisabled()` 2번(제목, 저자), `@FocusState` 1번, `role: .close` 1번 (`role: .close`는 지금도 맞음)
- V18 (MY-01) `MySentencesView.swift` 정렬 줄과 `ActionListView.swift` 메타 줄에 `ViewThatFits` 1번 이상씩. 대조군: 두 곳에 `isAccessibilitySize`로 가르는 분기 0번
- V19 (ACT-02, ACT-04) `ActionSuggestModel.title` == "이번 독서 문장으로 해볼 만한 것", `Chaekmeokja/`에 "오늘 먹은 문장으로" 0번 / 제안 생성 실패(503 등으로 제안 0개) → 화면 제목 "제안을 만들지 못했어요" / 제안 3개 → "이번 독서 문장으로 해볼 만한 것". 대조군: 실패 상태에서도 X와 "건너뛰기"가 모두 있음
- V20 (REV-12) 사진 3장: 1·2번째 → "다음 사진", 3번째 → "마치기", 앞 사진에서 3개를 남겨도 같음 / 사진 0장 → "마치기". 대조군: `ReviewModel.swift`에 "남기고" 0번
- V21 (SES-02) 첫 사진 표시 없음 → `ReadingModel` 팁 보임 true / 사진 1장이 큐에 들어감 → 표시 켜짐, 같은 화면에서 팁 false / 새 `ReadingModel`(같은 `UserDefaults`) → false. 대조군: 찍고 "다시 찍기"만 하고 큐에 넣지 않음 → 표시 꺼진 채
- V22 (SES-02) 로그아웃(`AppModel.logout()`) 뒤에도 첫 사진 표시는 남음 / 다른 `UserDefaults`(새 설치) → 팁 보임
- V23 (SES-02) `ReadingView.swift`에 "마음에 든 문장에 표시했다면", "그 쪽을 찍어 두세요. 끝나면 문장을 뽑아 정리해요" 각 1번, "책에 집중해 보세요" 1번 (그대로)
- V24 (CAP-01) 카메라 설정 실패(가짜 카메라가 실패) → `CaptureModel` 상태 `cameraUnavailable`, 셔터 꺼짐 / "다시 해 보기" → 설정 1번 더, 성공하면 미리보기 상태 / "다시 해 보기" 뒤 설정이 또 실패 → `cameraUnavailable` 그대로, 설정 합 2번, 셔터 꺼짐 / "닫기" → 닫기 1번. 대조군: 권한 거절 → `denied`(지금 그대로), 설정 0번
- V25 (CAP-01) `CaptureView.swift`에 "카메라를 켤 수 없어요" 1번, "다시 해 보기" 1번 이상, "설정 열기" 1번 (설정 열기는 지금도 맞음)
- V26 (SET-05) `DeleteReasonView.swift`: "취소"가 `.cancellationAction`에 1번, "계속"이 `safeAreaBar` 안 `dsPrimary(fullWidth: true)`, "바로 로그인이 끊기고, 7일 안에 모든 기록이 지워져요" 1번 / 알림 제목 "계정을 지울까요?", 본문 "되돌릴 수 없어요", "지우기" `role: .destructive`. 대조군: "계속" → 알림 → "지우기" → `DELETE /me` 1번(지금 흐름 그대로), 알림 "취소" → 0번
- V27 (REV-10, P-REV-04) `manualTexts` 1000자 → 200 / 1001자·빈 문자열 → 422 `VALIDATION_FAILED` / 10개 → 200, 11개 → 422
- V28 (MY-05) `editedText` 1000자 → 200 / 1001자 → 422 `VALIDATION_FAILED`. 대조군: 2001자 → 422 (지금도 맞음)
- V29 (MY-05, P-REV-04) `GET /app-config` `policies.manualTextMaxLength` == 1000, `policies.highlightEditMaxLength` == 1000, `actionContentMaxLength` == 200 (200은 지금도 맞음)
- V30 (MY-05) 1500자로 저장된 문장(DB에 직접)을 그대로 `GET /highlights/{id}` → 200, 본문 1500자 / 1500자로 고침 → 422, 문장 그대로
- V31 (IOS-22, MY-04) 복습 카드 연관 문장 page 48 → 출처 "다른 책, 48쪽", 줄 끝 `chevron.right`(소스 1번) / page null → 책 제목만 / 연관 문장 없음 → 줄 없음. 대조군: 따옴표는 복습 카드 문장에만(연관 문장 줄에 0번)
- V32 (문서) `design-system.md`에 "먹은"·"남긴" 규칙 줄 1개, "N개 더 보기"와 "접기" 규칙, 빈 상태 틀, 출처 줄 규칙이 있고 :234의 "먹음" 0번, 문구 표의 "오늘 먹은 문장으로 해볼 만한 것" 0번 / `screens.md`에 "복습 알림" 0번 / `conventions.md` 예시 `manualTextMaxLength` 1000, `highlightEditMaxLength` 1000

## Deferred

- 큰 글자(XXXL, AX5)와 다크 모드 모양은 테스트가 소스만 본다. 서재, S12, S14, 설정, 빈 상태 세 탭, 계정 지우기를 시뮬레이터 스크린샷으로 확인한다
- 시스템 큰 제목(탭 제목)이 큰 글자에서 어디까지 커지는지(14). 작으면 사람이 다시 정한다
- "책 추가 = 바로 독서 시작" 동작 자체(12에서 나옴, 사람이 따로 정함)
- 이미 1000자가 넘는 문장을 앱에서 고칠 때 글자 수 표시가 경고색으로 시작함. 따로 안내하지 않는다(드묾, 추정)
