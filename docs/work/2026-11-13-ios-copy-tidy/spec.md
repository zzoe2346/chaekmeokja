# Spec: 화면 문구 정리

intent: [intent.md](intent.md) · previous: 2026-11-12-ios-detail-tidy
depends: 2026-11-13-ios-edit-flow (같은 파일을 고침: `ActionDetailView`, `ActionListView`, `ReviewView`, `HighlightDetailModel`, `design-system.md` "말투", `screens.md`)
roadmap: none
linear: SEO-60
screens: none (시안 없음. 보고서 캔버스 https://claude.ai/artifact/U8xqDBtPdFcEyLTVn9XFKp 보드 `Copy.dc.html`, 캔버스 버전 1794505459-bba7)

## Design

서버와 API 계약은 바꾸지 않는다. 앱 화면 문구와 문서만 바꾼다. 줄 번호는 main `55617e5` 기준이다.

### 지우기 (SET-05, MY-09)

| 자리 | 지금 | 바뀜 |
| --- | --- | --- |
| `SettingsView.swift:148` S17 줄 | `Button("계정 삭제", …)` | `Button("계정 지우기", …)` |
| `DeleteReasonView.swift:17` 화면 제목 | `navigationTitle("계정 삭제")` | `navigationTitle("계정 지우기")` |
| `DeleteReasonView.swift:102` 확인 알림 버튼 | `Button("삭제", role: .destructive)` | `Button("지우기", role: .destructive)` |
| `ActionListView.swift:142` 밀어서 지우기 | `Label("삭제", systemImage: "trash")` | `Label("지우기", systemImage: "trash")` |

- 확인 알림 제목 "계정을 지울까요?"는 이미 "지우다"라 그대로.
- 주석 속 "삭제"는 화면 문구가 아니라 판정하지 않는다. 같은 파일의 따옴표 든 주석(`AccountDeleteModel:41,106` `"삭제"`, `ActionListModel:255` `"삭제"`)은 새 문구로 같이 고친다.

### 개수 단위 (MY-06, IOS-20, REV-14)

| 자리 | 지금 | 바뀜 |
| --- | --- | --- |
| `ActionListModel.swift:103` | `"해볼 것 \(counts.todo)"` | `"해볼 것 \(counts.todo)개"` |
| `ActionListModel.swift:104` | `"해본 것 \(counts.done)"` | `"해본 것 \(counts.done)개"` |
| `LibraryModel.swift:270` 표지 아래 | `"문장 \($0.count)"` | `"문장 \($0.count)개"` |
| `ReviewView.swift:269` | `"이 페이지의 다른 문장 보기 \(photo.otherSentenceCount)"` | `"이 페이지의 다른 문장 \(photo.otherSentenceCount)개 보기"` |

### 알림과 안내 한 줄씩 (LIB-05, SES-02)

- `BookDetailModel.swift:391` 409 `BOOK_HAS_OPEN_SESSION` 알림 제목 "읽고 있는 세션이 있어요" → "지금 이 책으로 독서하고 있어요". 본문 "독서를 끝낸 뒤에 지울 수 있어요"는 그대로.
- `ReadingView.swift:37` "책에 집중하세요" → "책에 집중해 보세요".

### 같은 뜻 같은 말 (ACT-02, IOS-04, SES-01, LIB-04, MY-07)

| 자리 | 지금 | 바뀜 |
| --- | --- | --- |
| `ActionSuggestView.swift:116, 131` | `Button("넘기기")` 2곳 | `Button("건너뛰기")` |
| `DesignSystem/Gallery/ComponentGallery.swift:46` 글자 버튼 예시 | `Button("넘기기")` | `Button("건너뛰기")` |
| `DesignSystem/Components/SentenceCard.swift:96` | `DSPartAction(title: "전체 보기", …)` | `"모두 보기"` |
| `BookPickerSheet.swift:65` | `Label("새 책 추가", systemImage: "plus")` | `Label("책 추가", systemImage: "plus")` |
| `BookDetailModel.swift:153` | `"이 책을 찾을 수 없어요"` | `"이 책을 찾지 못했어요"` |
| `ActionDetailModel.swift:113` | `"이 해보기를 찾을 수 없어요"` | `"이 해보기를 찾지 못했어요"` |

- 같은 이름을 부르는 주석(`ActionSuggestModel:210` `"넘기기"`, `SentenceCard:44`·`ComponentGallery:31` "전체 보기", `LibraryModel:386`·`BookPickerModel:35` `"새 책 추가"`, `ActionDetailModel:216` `"찾을 수 없어요"`)도 같이 고친다. 판정은 주석 밖만 본다.

### 실패 안내 (MY-05, CAP-01, CAP-09)

| 자리 | 지금 | 바뀜 |
| --- | --- | --- |
| `HighlightDetailModel.swift:384` 문장 지우기 실패 알림 | `"지우지 못했어요"` | `"지우지 못했어요. 다시 해 주세요"` |
| `CaptureModel.swift:316` 큐 쓰기 실패 | `"사진을 저장하지 못했어요"` | `"사진을 저장하지 못했어요. 다시 해 주세요"` |

- 그대로 두는 것(규칙에 맞음):
  - `ActionListModel.swift:289` "되살리지 못했어요": 실패하면 실행 취소 대상이 지워져(`hideBanner`) 다시 할 길이 없다.
  - `MySentencesModel.swift:356` "더 불러오지 못했어요": 바로 옆에 "다시 해 보기" 버튼이 있다.
  - `ActionSuggestModel.swift:350` 503 `ACTION_UNAVAILABLE` "다시 제안하지 못했어요. 잠시 뒤에 다시 해 주세요"와 `:356` 그 밖 "다시 제안하지 못했어요. 다시 해 주세요": 서버가 잠시 못 받는 때와 바로 다시 해도 되는 때를 가른다.
  - 불러오기 실패 제목 줄("~를 불러오지 못했어요")과 그 아래 줄·버튼.

### 진행 표시 (REV-08)

- `ReviewView.swift:206` 다시 찍은 사진 자리의 혼자 서는 안내 `Text("올리는 중")` → `Text("사진을 올리고 있어요")`(`ReviewModel:897` `.uploading` 문구와 같음).
- 그대로 두는 것: 띠 제목·개수 옆 "소화 중"(`ReviewView:165`, `ProgressBanner:27`), "\(n)장 올리는 중"(`ReviewModel:360`), 칩·섹션 "읽는 중", 문장 자리 "소화 중이에요"(`ReviewView:219`, "말투" 표의 "처리 중" 문구).

### 마침표 (SET-04, SET-05, LIB-05, MY-05, ACT-04, MY-09, REV-10, AUTH-04, IOS-17)

규칙: 한 문장이면 마침표 없음. 두 문장 이상이면 문장 사이에만 찍고 마지막 문장 뒤에는 찍지 않는다. 물음표는 그대로.

마지막 마침표를 지울 화면 문구 14곳:

| 자리 | ID |
| --- | --- |
| `SettingsView.swift:129` 로그아웃 확인 본문 | SET-04 |
| `SettingsModel.swift:305` `logoutBlockedMessage` | SET-04 |
| `DeleteReasonView.swift:39` 사유 화면 안내 | SET-05 |
| `AccountDeleteModel.swift:33` `confirmBody` | SET-05 |
| `AccountDeleteModel.swift:90` 올리지 않은 사진 문장 | SET-05 |
| `BookDetailModel.swift:362` `deleteConfirmMessage` | LIB-05 |
| `HighlightDetailModel.swift:90` `deleteConfirmMessage` | MY-05 |
| `ActionSuggestModel.swift:90` `statusDetail` | ACT-04 |
| `ActionDetailView.swift:100` 해보기 지우기 확인 본문 | MY-09 |
| `ReviewView.swift:330, 770` 직접 쓴 문장 지우기 확인 본문 2곳 | REV-10 |
| `AgreementView.swift:18, 34` | AUTH-04 |
| `UpdateRequiredView.swift:19` | IOS-17 |

- `AccountDeleteModel.swift:90`은 `confirmBody`가 마침표를 잃으므로 `"\(Self.confirmBody). 올리지 않은 사진 \(pendingPhotos)장도 지워져요"`로 잇는다.
- 판정 범위 밖: `DesignSystem/Gallery`의 예시 문장(책 문장 흉내, 화면 문구 아님), `APIClient`의 개발자용 오류 설명(`OpenAPIDocument`).

### 문서

- `docs/design/design-system.md` "말투" 절 끝에 네 줄(아래 "규칙 줄"). `2026-11-13-ios-edit-flow`가 더하는 "고치기 시트 틀" 줄 뒤에 둔다.
- `docs/design/design-system.md`: 167줄·247줄 "넘기기" → "건너뛰기", 169줄 "계정 삭제" → "계정 지우기", 191줄 "전체 보기" → "모두 보기".
- `docs/common/screens.md`: 60줄 "계정 삭제" → "계정 지우기", 84줄·96줄·118줄 "넘기기" → "건너뛰기", 125줄 "계정 삭제(사유 선택 입력)" → "계정 지우기(사유 선택 입력)", 172줄 "밀어서 삭제" → "밀어서 지우기", 180·181·184·185줄 "계정 삭제" → "계정 지우기". 보드 이름(`v2-DeleteReason` 등)은 그대로.

### 규칙 줄 (`design-system.md` "말투")

- 실패 안내: "<무엇을> ~하지 못했어요. 다시 해 주세요". 서버가 잠시 받지 못할 때(503)는 "잠시 뒤에 다시 해 주세요". 바로 옆에 다시 하기 버튼이 있거나 다시 할 길이 없으면 앞 문장만 쓴다. 불러오기 실패 제목("~를 불러오지 못했어요")은 아래 줄이나 버튼이 다시 하는 길을 말한다.
- 진행 표시: 칩, 띠 제목, 개수 옆 같은 짧은 자리는 "~ 중"("소화 중", "2장 올리는 중"). 혼자 서는 안내 문장은 "~하고 있어요"("사진을 올리고 있어요"). 위 표의 "소화 중이에요"는 은유 문장이라 그대로 쓴다.
- 마침표: 한 문장이면 찍지 않는다. 두 문장 이상이면 문장 사이에만 찍고 마지막 문장 뒤에는 찍지 않는다. 물음표는 그대로.
- 같은 뜻 같은 말: "지우기"("삭제" 쓰지 않음), "건너뛰기"("넘기기" 쓰지 않음), "모두 보기"("전체 보기" 쓰지 않음), "책 추가", "~를 찾지 못했어요"("찾을 수 없어요" 쓰지 않음).

## Decisions

<!-- 읽음: .claude/skills/design/SKILL.md (절차), docs/work/README.md, docs/design/design-system.md "말투"·"화면 표기"·버튼 절 (규칙 자리), docs/dev/testing.md "Worker and iOS" (iOS 테스트 규칙), docs/work/2026-11-12-ios-detail-tidy/{intent,spec,report}.md (문구 정리 선례, 소스 읽기 테스트), work/2026-11-13-ios-edit-flow/docs 브랜치의 intent·spec (먼저 머지될 형제 폴더), 감사 노트 2026-11-12-ios-consistency-audit.md "묶음 B", 보고서 캔버스 Copy.dc.html (사용자 결정), docs/common/screens.md·conventions.md (화면 말), ios 앱 소스와 DesignSystem 소스 (지금 문구, 위 표의 file:line), ios/ChaekmeokjaTests·Packages/*/Tests (머지된 테스트) -->
- 다룰 문구 묶음(1~6)은 사용자가 정했다 (intent)
- "읽고 있는 세션이 있어요" → "지금 이 책으로 독서하고 있어요". 사용자가 골랐다. "이 책을 읽고 있어요"는 책 상태 "읽는 중"과 헷갈려 버렸다 (intent)
- 계정 화면은 "계정 지우기", 확인 버튼은 "지우기". 확인 제목 "계정을 지울까요?"와 책·문장·해보기 확인 버튼("지우기")이 이미 이 말이다
- "이 페이지의 다른 문장 보기 N" → "이 페이지의 다른 문장 N개 보기". 단위만 붙인 "보기 2개"는 보는 것이 2개처럼 읽힌다. "1개 더 보기"("화면 표기")처럼 개수가 동사 앞이다
- "새 책 추가" → "책 추가". 누르면 여는 시트 제목이 "책 추가"(S04)다. 버튼과 도착 화면 이름을 맞춘다
- 마침표는 마지막 문장 뒤에 찍지 않는다. 2026-11-13 main의 두 문장 이상 화면 문구가 35곳 마침표 없음, 6곳 있음이라 많은 쪽을 따른다. 한 문장 규칙과도 한 꼴이 된다. 알림 본문(`.alert` message)도 같은 규칙을 따른다 (보고서 기준 3)
- 실패 꼬리는 "다시 할 수 있고, 옆에 다시 하기 버튼이 없을 때"만 붙인다. "되살리지 못했어요"(다시 할 길 없음), "더 불러오지 못했어요"(옆에 "다시 해 보기")는 그대로 둔다. 감사가 짚은 `ActionSuggestModel:350`과 `:356`은 503과 그 밖을 가르는 의도된 차이라 그대로 둔다
- 진행 표시는 짧은 자리 "~ 중", 혼자 서는 문장 "~하고 있어요". 이 규칙에 어긋나는 곳은 `ReviewView:206` 하나다. "소화 중"(띠 제목)과 "소화 중이에요"(문장 자리)는 각각 규칙에 맞아 그대로 둔다
- "모두 보기"로 맞추는 `SentenceCard`는 `DesignSystem` 패키지 안이다. 문구가 패키지에 박혀 있어 패키지 소스를 고친다
- 해보기 제안 문구 시트의 "완료"는 보고서가 "저장"을 제안했지만 `2026-11-13-ios-edit-flow`가 그대로 두기로 정했다(서버에 저장하지 않음). 이 폴더도 따른다
- `2026-11-13-ios-edit-flow`가 바꾸는 S18 메뉴("해보기 지우기", "해보기 고치기")와 책 추가 버리기 확인은 여기서 다시 정하지 않는다. 같은 파일을 고치므로 depends에 둔다
- 문구 대조는 앞 폴더처럼(`TabBarKeptTests`) 테스트가 `ios/Chaekmeokja`와 `ios/Packages/DesignSystem/Sources`의 `.swift` 소스를 읽어 센다. 모델 값이 있는 문구는 모델로 판정한다
- 소스 셈의 "화면 문구"는 주석 줄(앞 공백 뒤 `//`)을 뺀 줄의 큰따옴표 문자열이다. 주석은 문구가 아니라서 판정하지 않는다
- `screens.md`의 S15·S18 기능 설명 "삭제"(123·126줄)는 버튼 문구가 아니라 두고, 126줄은 `ios-edit-flow`가 고치는 줄이라 건드리지 않는다. `conventions.md` API 표의 "삭제"·"넘기기"는 API 설명이라 두고, 서버 에러 `message`("책을 찾을 수 없어요" 같은 것)도 둔다 (intent Out of scope)
- 테스트 이름에만 옛 문구가 든 머지된 테스트(`BookPickerTests` "SES-01 V1 … \"새 책 추가\"", `ActionSuggestFinishTests` "ACT-02 V10 넘기기 …"·"ACT-02 V14 … 넘기기 …", `ActionSuggestLoadTests` "ACT-04 V21 … 넘기기 …", `SentenceCardTests` "IOS-04 V9 … 전체 보기 …"의 이름)는 판정이 바뀌지 않아 이름을 고치지 않는다
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ActionListTests.swift` "MY-06 V1 …", "QA8-05 …", "MY-06 V6 …"의 `todoHeader`·`doneHeader` 기대값 (새 동작: V4)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ActionDeleteUndoTests.swift` "MY-09 V9 …", "MY-09 V9b …", "MY-09 V10 …", "MY-09 V13 …", "MY-09 V13b …"의 `todoHeader`·`doneHeader` 기대값 (새 동작: V4)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/ActionDetailTests.swift` "MY-09 V19 …", "MY-09 V19b …"의 `todoHeader` 기대값 (새 동작: V4), "MY-07 V16 상세 404 → …"의 `notFoundMessage` (새 동작: V12)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/LibraryCoverTests.swift` "IOS-20 V7 …"의 `captionText == "문장 4"` (새 동작: V5)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/BookEditTests.swift` "LIB-05 V28 …"의 알림 제목 `"읽고 있는 세션이 있어요"` (새 동작: V7)와 `deleteConfirmMessage` 끝 마침표 (새 동작: V17)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/BookDetailTests.swift` "LIB-04 V25 …"의 `notFoundMessage` (새 동작: V12)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/HighlightPageDeleteTests.swift` "MY-05 V35 …"의 확인 본문 끝 마침표 (새 동작: V17), "MY-05 V36 …"의 `deleteError == "지우지 못했어요"` (새 동작: V13)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CaptureConfirmCardTests.swift` "CAP-01 V7 …", `ios/ChaekmeokjaTests/CaptureOriginalViewerTests.swift` "CAP-09 V21 …", "CAP-01 V15 …"의 `message == "사진을 저장하지 못했어요"` (새 동작: V14)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AccountDeleteTests.swift` "SET-05 V25 …", "SET-05 V26 …"의 `confirmMessage` 기대값과 `ios/ChaekmeokjaTests/AccountDeleteFakes.swift`의 `confirmBody` (새 동작: V17)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/SettingsLogoutTests.swift` "SET-04 V15 …"의 `logoutBlockedMessage` 끝 마침표 (새 동작: V17)
- 고칠 머지된 테스트: `ios/Packages/DesignSystem/Tests/DesignSystemTests/SentenceCardTests.swift` "IOS-04 V9 …", `ComponentGallerySampleTests.swift` "IOS-10 V20 …"의 `showAll?.title == "전체 보기"` (새 동작: V10)
- Dependencies: none

## Verify

- V1 (SET-05) `SettingsView.swift`에 `Button("계정 지우기"` 1번, `"계정 삭제"` 0번 / `DeleteReasonView.swift`에 `navigationTitle("계정 지우기")` 1번, `Button("지우기", role: .destructive)` 1번, `Button("삭제"` 0번. 대조군: `DeleteReasonView.swift`에 `"계정을 지울까요?"` 1번 (지금도 맞음: 대조군만)
- V2 (MY-09) `ActionListView.swift`에 `Label("지우기", systemImage: "trash")` 1번, `Label("삭제"` 0번
- V3 (SET-05, MY-09) `ios/Chaekmeokja`와 `ios/Packages/DesignSystem/Sources`의 `.swift`에서 주석 줄을 뺀 큰따옴표 문자열에 `삭제` 0번. 대조군: 같은 셈이 `지우기`를 1번 이상 찾음 (지금도 맞음: 대조군만)
- V4 (MY-06) counts {todo: 3, done: 4} → `todoHeader == "해볼 것 3개"`, `doneHeader == "해본 것 4개"` / counts {0, 2} → `todoHeader == "해볼 것 0개"`, `doneHeader == "해본 것 2개"`
- V5 (IOS-20) 문장 4개인 읽는 책 → 표지 `captionText == "문장 4개"` / 1개 → `"문장 1개"`
- V6 (REV-14) `ReviewView.swift`에 `"이 페이지의 다른 문장 \(photo.otherSentenceCount)개 보기"` 1번, `"이 페이지의 다른 문장 보기` 0번
- V7 (LIB-05) 책 지우기 409 `BOOK_HAS_OPEN_SESSION` → `openSessionAlert?.title == "지금 이 책으로 독서하고 있어요"`, `message == "독서를 끝낸 뒤에 지울 수 있어요"`. 대조군: 500 → `openSessionAlert == nil`, `deleteError == "지우지 못했어요. 다시 해 주세요"` (지금도 맞음: 대조군만)
- V8 (SES-02) `ReadingView.swift`에 `"책에 집중해 보세요"` 1번, `"책에 집중하세요"` 0번
- V9 (ACT-02) `ActionSuggestView.swift`에 `Button("건너뛰기")` 2번 / V3의 셈 범위에서 주석 밖 `"넘기기"` 0번. 대조군: `ReviewView.swift`에 `Button("건너뛰기")` 1번 (지금도 맞음: 대조군만)
- V10 (IOS-04) 91자 서재 카드 → `parts.showAll?.title == "모두 보기"`. 대조군: 90자 서재 카드, 단독 화면 → `showAll == nil` (지금도 맞음: 대조군만)
- V11 (SES-01) `BookPickerSheet.swift`에 `Label("책 추가", systemImage: "plus")` 1번, `"새 책 추가"` 0번. 대조군: `BookAddView.swift`에 `navigationTitle("책 추가")` 1번 (지금도 맞음: 대조군만)
- V12 (LIB-04, MY-07) 책 상세 `GET /books/{id}` 404 → `notFoundMessage == "이 책을 찾지 못했어요"` / 해보기 상세 404 → `notFoundMessage == "이 해보기를 찾지 못했어요"` / V3의 셈 범위에서 주석 밖 `찾을 수 없어요` 0번. 대조군: 책 상세 연결 실패 → `failureMessage == "책을 불러오지 못했어요"`, `notFoundMessage == nil` (지금도 맞음: 대조군만)
- V13 (MY-05) 문장 지우기 DELETE 500 → `deleteError == "지우지 못했어요. 다시 해 주세요"`, `isDeleteErrorPresented == true`, 화면 그대로. 대조군: DELETE 404 → 닫힘, `.deleted` 1번 (지금도 맞음: 대조군만)
- V14 (CAP-01, CAP-09) 쓰기 실패 큐에서 확인 카드 완료 → `message == "사진을 저장하지 못했어요. 다시 해 주세요"`, 닫기 0번 / 원본 보기에서 같은 실패 → 같은 문구. 대조군: 쓰기 성공 → `message == nil`, 닫기 1번 (지금도 맞음: 대조군만)
- V15 (MY-09, MY-01, ACT-04) 그대로 두는 실패 문구: restore 410 → 띠 `"되살리지 못했어요"` / 더 불러오기 연결 실패 → `loadMoreMessage == "더 불러오지 못했어요"` / 다시 제안 503 → `"다시 제안하지 못했어요. 잠시 뒤에 다시 해 주세요"`, 연결 실패 → `"다시 제안하지 못했어요. 다시 해 주세요"` (지금도 맞음: 규칙에 맞아 그대로 두는 줄)
- V16 (REV-08) `ReviewView.swift`에 `Text("사진을 올리고 있어요")` 1번, `Text("올리는 중")` 0번. 대조군: 이 세션 큐에 1장 → `uploadBannerText == "1장 올리는 중"`, `ReviewView.swift`에 `Text("소화 중")` 1번, `Text("소화 중이에요")` 1번 (지금도 맞음: 대조군만)
- V17 (SET-04, SET-05, LIB-05, MY-05, ACT-04) 모델 문구의 끝 마침표: 큐에 2장 → `logoutBlockedMessage == "사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요"` / 올리지 않은 사진 3장 → `confirmMessage == "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요. 올리지 않은 사진 3장도 지워져요"`, 0장 → `"남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요"` / 책 `deleteConfirmMessage == "이 책에서 남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요"` / 문장 `deleteConfirmMessage == "목록과 검색에서 빠져요. 이 문장에서 나온 해보기는 남고, 출처는 지운 문장으로 보여요"` / 해보기 제안 503 → `statusDetail == "남긴 문장은 모두 저장됐어요. 잠시 뒤에 다시 해 보거나 넘어가도 돼요"`
- V18 (MY-09, REV-10, AUTH-04, IOS-17, SET-04, SET-05) `ios/Chaekmeokja`와 `ios/Packages/DesignSystem/Sources`(`Gallery/` 빼고)의 `.swift`에서 주석 밖 줄에 한글 뒤 마침표로 끝나는 문자열(`[가-힣]\."`) 0번. 대조군: 같은 셈이 `어떻게 할까요?"`(`WarningCard`)를 1번 찾고, `Gallery/`를 넣으면 `[가-힣]\."`를 1번 이상 찾음 (지금도 맞음: 대조군만)
- V20 (IOS-17, SET-05, REV-10, AUTH-04, MY-09, SET-04) 뷰 문구 전문: `UpdateRequiredView.swift`에 `"이 버전은 더 이상 쓸 수 없어요. 남긴 문장과 해보기는 그대로 있어요"` 1번 / `DeleteReasonView.swift`에 `"계정을 지우면 남긴 문장, 찍은 사진, 해보기가 모두 지워지고 되돌릴 수 없어요"` 1번 / `ReviewView.swift`에 `Text("이 사진에서 남길 문장에서 빠져요")` 2번 / `AgreementView.swift`에 `"책먹자를 쓰려면 아래 내용을 확인해 주세요"` 1번, `"시작하기를 누르면 위 약관과 처리방침을 확인한 것으로 봐요"` 1번 / `ActionDetailView.swift`에 `"해볼 것과 해본 것 목록에서 빠져요"` 1번 / `SettingsView.swift`에 `"다시 로그인하면 남긴 문장을 그대로 볼 수 있어요"` 1번 (두 문장이면 사이 마침표가 남는지 함께 봄)
- V19 (문서) `docs/design/design-system.md` "말투" 절(다음 `## `까지)에 `다시 해 주세요`가 든 줄, `하고 있어요`가 든 줄, `마침표`가 든 줄, `건너뛰기`가 든 줄이 각각 1번 이상 / 파일 전체에 `넘기기` 0번, `전체 보기` 0번, `계정 삭제` 0번 / `docs/common/screens.md`에 `계정 삭제` 0번, `밀어서 삭제` 0번, `넘기기` 0번, `계정 지우기` 1번 이상. 대조군: `screens.md`에 `v2-DeleteReason` 1번 (지금도 맞음: 대조군만)

## Deferred

- 지운 문장을 부르는 말 통일(감사 노트 "지운 문장 표현 4가지"): 사용자가 이번 묶음에 넣지 않음 (intent Out of scope)
- 해보기 제안 문구 시트 "완료" → "저장": `2026-11-13-ios-edit-flow`가 뜻이 달라 그대로 두기로 함
- `conventions.md` API 표와 서버 에러 `message`의 "삭제", "찾을 수 없어요", "넘기기": API 설명과 서버 문구라 서버 쪽 정리 때
- 소스 셈은 한 줄 안의 큰따옴표 문자열만 본다. 여러 줄 문자열과 문자열을 `+`로 잇는 곳은 보지 않는다. 화면에서 실제로 보이는지는 시뮬레이터 QA로 본다
