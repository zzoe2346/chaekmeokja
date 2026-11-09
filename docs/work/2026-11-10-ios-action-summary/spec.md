# Spec: 해보기 제안과 독서 완료 요약 화면

intent: [intent.md](intent.md) · previous: [2026-11-09-ios-reading-session](../2026-11-09-ios-reading-session/spec.md)
depends: none
roadmap: none
linear: SEO-51
screens: v2-Action, v2-ActionUnavailable, v2-ActionRegenUsed, v2-Summary, v2-SummaryNotify (캔버스 버전 1794233538-7783)

## Design

API 계약은 바꾸지 않는다. 서버 코드도 바꾸지 않는다. 앱과 `APIClient` 패키지만 고친다. 동작 기준은 [`2026-11-05-action-suggest`](../2026-11-05-action-suggest/spec.md)의 API 절이다.

### 놓는 곳

```
ios/Chaekmeokja/Features/
├── Session/        (고침) SessionFlowView의 .action → ActionSuggestView, .summary → SummaryView. SessionPlaceholderView 지움
├── ActionSuggest/  ActionSuggestView(S10), ActionSuggestModel, ActionEditSheet
├── Summary/        SummaryView(S11), SummaryModel, NotifyAskSheet
├── Library/        (고침) LibraryModel.openPending의 .action → presentSession(.action)
└── Settings/       (고침) 시간 휠과 권한 묻기를 S11과 같이 쓰게 꺼냄
ios/Packages/APIClient/Sources/APIClient/Features/
├── ActionSuggestionAPI.swift  suggestions(sessionId:), regenerate(sessionId:keepIds:), finish(sessionId:accept:idempotencyKey:)
├── SessionSummaryAPI.swift    summary(sessionId:)
├── SettingsAPI.swift   (고침) SettingsChange에 notificationAsked
└── AppConfigAPI.swift  (고침) AppConfig에 maxRegenerations
```

- 화면 모델은 `Features/`의 프로토콜만 받는다(ADR 0030). 새 API는 새 프로토콜로 둔다. 머지된 테스트 가짜가 기존 프로토콜을 따라 컴파일이 깨지지 않게 한다(ios-settings와 같음).
- `finish`는 `Idempotency-Key` 헤더와 201을 쓰므로 원시 요청(`rawSend`)으로 보낸다(ios-reading-session 마치기와 같음).
- 세션 경로 값(`SessionRoute.action(sessionId:)`, `.summary(sessionId:)`)은 그대로 둔다. 머지된 테스트가 이 모양으로 비교한다.

### 들어가는 길

| 어디서 | 무엇이 | 경로 |
| --- | --- | --- |
| S08 마치기 | `next: action` / `summary` (이미 있음) | `.action` / `.summary` |
| S05 독서 끝 | 사진 없음 (이미 있음) | `.summary` |
| S03 이어서 하기 | "해보기 고르기" 줄 누름 | `presentSession(.action(sessionId))` |

`.unknown` 줄은 지금처럼 아무것도 하지 않는다.

### S10 해보기 제안 (`v2-Action`)

들어오면 `POST /sessions/{id}/action-suggestions`와 `GET /sessions/{id}/summary`를 함께 부른다.

| 응답 | 화면 |
| --- | --- |
| 200 `proposed` | 카드 1~3개(`slot` 순). 처음엔 아무것도 고르지 않음 |
| 200 `finished` | 바로 `.summary` |
| 409 `NO_HIGHLIGHTS` | 바로 `.summary` |
| 409 `INVALID_STATE` | `.review` (되짚어 보기를 마치지 않은 세션) |
| 409 `SUGGESTION_IN_PROGRESS` | "해보기를 만들고 있어요" + "다시 해 보기"(다시 POST). 저절로 다시 부르지 않음 |
| 503 `ACTION_UNAVAILABLE` | `v2-ActionUnavailable`: "지금은 해보기를 만들지 못했어요" / "남긴 문장은 모두 저장됐어요. 잠시 뒤에 다시 해 보거나 넘어가도 돼요." / "다시 해 보기"(다시 POST), 아래 "넘기기" → `.summary`(finish 부르지 않음) |
| 404 | `closeSession(notice: "독서를 찾지 못했어요")` |
| 연결 실패, 다른 에러 | "해보기를 불러오지 못했어요" / "다시 해 보기" |

- 불러오는 중: 제목 "오늘 먹은 문장으로 해볼 만한 것" 아래 진행 표시 "해보기를 만들고 있어요"(LLM이 10초까지 걸린다).
- 머리 가운데: 요약 응답으로 "<읽은 시간> 읽고 문장 <savedCount>개". 요약을 받지 못하면 비운다. 읽은 시간 표기는 아래 S11과 같다.
- 머리 왼쪽 닫기(X): 묻지 않고 `closeSession(notice: nil)`. 서버 상태는 `generated`로 남아 서재 "이어서 하기"에 나온다(ACT-07).
- 카드: 문구(고쳤으면 고친 문구), 아래 근거 문장(`sources[].text`, “ ”로 감쌈, 여러 개면 줄마다). 누르면 고름·풂. 고르면 시안의 체크와 배경.
- 카드의 "고치기"(연필 버튼, 접근성 이름 "문구 고치기") → `ActionEditSheet`.
  - 글 입력, 처음 값은 지금 문구. 카운터 "N / <actionContentMaxLength>"(글자 수). 최대를 넘게 입력할 수 없다.
  - "완료": 앞뒤 공백을 지운 글이 비면 꺼짐. 누르면 카드 문구를 바꾸고 그 카드를 고른다.
  - 고친 문구는 기기에만 둔다. 저장(finish) 때 `content`로 보낸다. LLM 문구와 같으면 보내지 않는다.
- 아래 버튼
  - 위: "N개 저장"(N = 고른 수). 0개면 "저장"으로 보이고 꺼짐.
  - 아래 왼쪽 "다시 제안받기", 오른쪽 "넘기기".
  - 그 아래 "다시 제안받기 N번 남았어요. 고르지 않은 것만 바뀌어요"(`regenerationsLeft`).
- 저장: `finish { accept: [고른 것 slot 순, 고친 것은 content] }` → 201 → `.summary`.
- 넘기기: `finish { accept: [] }` → 201 → `.summary`.
- 다시 제안받기: `regenerate { keepIds: 고른 것 }` → 200이면 고르지 않은 카드만 응답으로 바꾼다. 고른 카드와 그 고친 문구는 그대로.
  - 모두 골랐으면 꺼짐(바꿀 것이 없음, 서버 422).
  - `regenerationsLeft` 0이면 꺼짐(`v2-ActionRegenUsed`). 안내는 "다시 제안은 한 번 독서에 <maxRegenerations>번까지예요". `maxRegenerations`가 없으면(옛 캐시) "다시 제안을 다 썼어요".
  - 409 `REGENERATE_LIMIT` → 남은 횟수 0으로 둔다.
  - 503 → 카드 그대로, 띠 "다시 제안하지 못했어요. 잠시 뒤에 다시 해 주세요". 남은 횟수 그대로.
- finish·regenerate의 다른 실패
  - 422 `VALIDATION_FAILED`(다른 기기에서 바뀐 제안 등) → 제안을 다시 불러온다(POST). 고름은 지운다.
  - 409 `SUGGESTION_IN_PROGRESS` → 띠 "해보기를 만들고 있어요. 잠시 뒤에 다시 해 주세요".
  - 404 → `closeSession(notice: "독서를 찾지 못했어요")`.
  - 연결 실패·5xx → 띠 "저장하지 못했어요. 다시 해 주세요"(regenerate는 "다시 제안하지 못했어요. 다시 해 주세요"). 고름 그대로.
- 요청 하나가 도는 동안 저장·넘기기·다시 제안받기·고치기·카드 누르기를 끈다.

### finish의 `Idempotency-Key`

- 같은 본문으로 다시 보낼 때는 같은 키, 본문(고름·문구)이 바뀌면 새 키(`UUID().uuidString.lowercased()`).
- 키는 화면 모델에만 둔다. 앱이 죽으면 버린다. 서버는 이미 마친 세션의 finish에 저장된 해보기로 201을 준다(action-suggest finish 2번).

### S11 독서 완료 요약 (`v2-Summary`)

들어오면 `GET /sessions/{id}/summary`, 그리고 `GET /sessions/{id}` → `GET /books/{bookId}`로 책 제목.

- 위: 책 제목(받지 못하면 줄 없음), 큰 제목 "오늘 먹은 문장 N개"(`savedCount`). 0개면 "오늘의 독서를 마쳤어요".
- 숫자 셋(가로 3칸): 읽은 시간, "N장" 찍은 사진(`photoCount`), "N개" 남긴 문장(`savedCount`).
  - 읽은 시간(`readSeconds`): 60초 미만 "1분 미만", 1시간 미만 "N분"(버림), 그 위 "N시간 M분"(M이 0이면 "N시간").
- "저장한 해보기" 묶음: `actions`가 있을 때만. 머리 오른쪽 "N개", 줄마다 문구. 아래 "해보기 탭에서 언제든 다시 볼 수 있어요".
- 아래 "확인" → `closeSession(notice: nil)`.
- 불러오는 중 뼈대. 요약 404 → `closeSession(notice: "독서를 찾지 못했어요")`. 다른 실패 → "요약을 불러오지 못했어요" / "다시 해 보기", 아래 "확인"은 그대로 둔다(갇히지 않게).
- 닫기 버튼은 없다(시안대로). 확인이 나가는 길이다.

### 알림 시간 묻기 (`v2-SummaryNotify`, ACT-06)

요약의 `askNotification`이 true면 요약을 그린 뒤 `GET /me`를 부른다.

- `GET /me`가 실패하면(연결 실패, 5xx) 켜져 있지 않은 것으로 보고 "21:00"으로 시트를 띄운다. 놓치면 다시 묻지 않으므로 묻는 쪽으로 틀린다. 이미 켠 사용자가 "좋아요"를 누르면 같은 값이 다시 저장될 뿐이다.
- `GET /me`의 `reviewEnabled`가 이미 true면 시트를 띄우지 않고 `PATCH {notificationAsked: true}`만 보낸다.
- 아니면 `NotifyAskSheet`를 띄운다. 처음 시간은 `GET /me`의 `reviewTime`(받지 못하면 ios-settings와 같이 "21:00").
  - "다시 꺼내 드릴까요?" / "남긴 문장 하나를 하루에 한 번, 정한 시간에 알림으로 보내 드려요"
  - "알림 시간" 줄과 "오후 9:00". 누르면 S17과 같은 휠을 줄 아래에 편다(단위 `reviewTimeStepMinutes`, 맞지 않는 값은 그 시의 0분).
  - 아래 "<step>분 단위로 고를 수 있어요. 설정에서 언제든 바꿔요".
  - "좋아요", "나중에".
- "좋아요"(SET-01 알림 켜기와 같은 권한 규칙):
  - 권한 허락(`notDetermined`에서 허락, `authorized`·`provisional`·`ephemeral`) → `registerAfterPermission()` → `PATCH {reviewEnabled: true, reviewTime, timeZone, notificationAsked: true}` → 200이면 시트를 닫는다.
  - 거절·`denied` → `PATCH {notificationAsked: true}`, 시트를 닫고 S11 묶음 아래 안내 "기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요".
  - PATCH 실패 → 시트에 남고 "저장하지 못했어요. 다시 해 주세요". 다시 누르면 권한을 다시 보고 같은 순서.
  - 도는 동안 "좋아요"·"나중에"를 끈다.
- "나중에"나 시트를 내림 → 시트를 닫고 `PATCH {notificationAsked: true}` 1번. 실패해도 다시 보내지 않는다.

### 같이 고칠 문서

- `docs/common/screens.md`: 이동 그림의 `S10 -.->|나가기| S03`을 실선으로, "확실하지 않은 이동"의 S10 나가기 줄을 지운다.

## Decisions

- 범위: S10, S11, 알림 묻기 시트, 서재 해보기 줄 연결을 한 폴더에 넣고 임시 화면을 지운다(사람이 정함, intent Q1).
- 저장 전 문구 고치기(ACT-03)를 카드의 고치기 시트로 넣는다. 시안에 없어 더한다(사람이 정함, intent Q2).
- S10 닫기는 묻지 않고 서재로 간다(사람이 정함, intent Q3). screens.md "확실하지 않은 이동"의 S10 나가기 줄을 실선으로 바꾸고 지운다.
- 알림 묻기의 "좋아요"·"나중에"·거절 처리(사람이 정함, intent Q4). "나중에"도 다시 묻지 않는다.
- 위험 라운드: 물을 것 없음(새 인프라·유료·외부 서비스·계약 변경 없음, 사람이 확인).
- finish 키는 본문마다 하나, 화면 모델에만 둔다. 같은 본문 재시도는 같은 키라 두 번 저장되지 않고, 앱이 죽은 뒤의 새 키도 서버가 마친 세션에 저장된 결과를 준다. 고름을 바꾼 뒤 같은 키를 쓰면 `422 IDEMPOTENCY_KEY_REUSED`가 나므로 본문이 바뀌면 새 키다. 버린 것: 세션마다 키를 디스크에 두기(마치기 키처럼). 서버가 마친 상태로 막아 얻는 것이 없다. (위험: 중복, 묻지 않음)
- 요청이 도는 동안 버튼을 끈다. 두 번 누른 다시 제안이 LLM을 두 번 부르지 않게 한다(서버도 `SUGGESTION_IN_PROGRESS`·호출 상한 6으로 막는다). (위험: 자원소모, 묻지 않음)
- `409 SUGGESTION_IN_PROGRESS`에 저절로 다시 부르지 않는다. 간격 숫자를 코드에 두지 않고(루트 CLAUDE.md "정책 숫자"), 다른 기기·늦은 요청과 겹쳐 부르는 것을 사용자 손으로만 한다. (위험: 동시성, 묻지 않음)
- 503 첫 제안 뒤 "넘기기"는 finish를 부르지 않고 S11로 간다. 상태가 `none`이라 finish는 `409 INVALID_STATE`다. 그 세션은 서재 이어서 하기에 남지 않는다(서버 `pending`은 `generated`만).
- 알림 묻기 PATCH가 실패하면 "좋아요"는 시트에 남겨 다시 하게 하고, "나중에"는 다시 보내지 않는다. `askNotification`은 처음 문장 세션의 요약에서만 true라 놓치면 다시 묻지 않는다. 켜려던 사용자만 다시 할 기회를 준다. (위험: 부분실패, 묻지 않음)
- 이미 알림을 켠 사용자(`reviewEnabled` true)에게는 시트를 띄우지 않고 `notificationAsked`만 바꾼다. 켠 사람에게 켜겠냐고 묻지 않는다.
- 권한이 거절이면 `reviewEnabled: true`를 보내지 않는다(ios-settings와 같음).
- 권한 묻기와 시간 휠은 S17의 것을 꺼내 함께 쓴다. `SettingsModel`의 권한 판단(`permissionGranted`)과 `ReviewTimePicker`가 `SettingsModel`에 묶여 있어, 시간 값과 단위만 받는 휠과 권한 함수로 나눈다. 같은 규칙이 두 벌이 되지 않게 한다.
- `SettingsChange`에 `notificationAsked`를 더한다(값이 있을 때만 보냄). init의 마지막 인자로 기본값 nil을 두어 머지된 `SettingsPermissionTests`·`SettingsTimePickerTests`·`SettingsChangeTests`의 호출이 그대로 컴파일된다. 서버 `PATCH /me/settings`는 이미 받는다(user-settings spec).
- `AppConfig`에 `maxRegenerations`를 더한다(`/app-config` `policies`에 이미 있음). 다 쓴 안내의 숫자를 코드에 두지 않는다.
- S10 머리의 읽은 시간과 문장 수는 `GET …/summary`로 채운다. 제안 응답에는 없다. 요약은 `reviewing` 세션에도 답한다(action-suggest spec).
- S11 책 제목은 `GET /sessions/{id}` → `GET /books/{bookId}`로 받는다. S05와 같다(ios-reading-session Assumptions 6).
- S11 저장한 해보기 줄에 근거 문장을 두지 않는다. 시안(`v2-Summary`)에는 있지만 요약 응답의 `actions`는 `id`·`content`뿐이다. 계약을 바꾸지 않는다(intent Out of scope). 시안을 고치자고 알린다(Deferred).
- S11 숫자 칸 이름은 시안대로 "남긴 문장"이다(screens.md 표의 "먹은 문장"은 큰 제목에만).
- 화면 문구는 시안대로 쓰고, 시안에 없는 문구(불러오는 중, 에러, 띠, 0개 제목, 권한 안내)는 이 spec의 것을 쓴다.
- 문장 글, 제안 문구, 고친 문구는 로그·오류 값 설명에 남기지 않는다(루트 CLAUDE.md). (위험: 데이터노출, 묻지 않음)
- 기능 ID는 ACT-01~07을 쓴다(action-suggest와 같은 ID, 앱 쪽 완료 기준은 이 폴더 intent).
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/PendingOpenTests.swift` "REV-13 V12 pending의 review 줄(sessionId \"se_p\")을 누름 → .review(\"se_p\"). 대조군: action 줄 → 세션 화면 없음" (새 동작: V20). 대조군을 `.unknown` 줄로 바꾼다.
- 머지된 `SessionCloseTests` "SES-03 V79 .action·.summary 임시 화면의 \"서재로 돌아가기\"…"는 `closeSession` 뒤 서재 다시 부르기만 판정해 새 동작과 부딪히지 않는다. 그대로 둔다. S10 닫기와 S11 확인이 같은 `closeSession(notice: nil)`을 부른다(V5, V27).
- Dependencies: none

<!-- Verify 다시 보기(verify-reviewer): Missing 3·Weak 4 모두 받아들여 V13b·V14b·V15b·V18b·V20b·V26b·V29b를 더하고 V35를 고침. GET /me 실패 동작을 정함 -->
<!-- 읽음: action-suggest intent·spec·report(Changes·Assumptions), ios-reading-session·ios-settings·ios-actions-books report Changes·Assumptions, ios-settings spec, screens.md S10·S11·이동·시안, design/README.md, 캔버스 보드 5장(버전 1794233538-7783), risk.md, ios/CLAUDE.md, openapi.yaml SessionSummary·SessionResponse·MeResponseOnboarding, conventions.md app-config, SessionRoute·SessionFlowView·LibraryModel.openPending·ReviewModel.complete·ReadingModel·SettingsModel·PushRegistrar·SettingsAPI·AppConfigAPI·ActionsAPI, 머지된 테스트 PendingOpenTests·SessionCloseTests·ReviewCompleteTests·ReadingEndTests·ReadingEntryTests, 공유 노트 ios-reading-session-stopped -->

## Verify

- 들어가기 (ACT-01·07)
  - V1 (ACT-01) `.action("se_1")` 화면이 뜸 → `POST /sessions/se_1/action-suggestions` 1번, `GET /sessions/se_1/summary` 1번
  - V2 (ACT-01) 200 `proposed` 제안 3개(slot 1·2·3) → 카드 3개가 slot 순, 각 카드에 근거 문장 글, 고른 것 0개, 저장 버튼 꺼짐 / 제안 1개 → 카드 1개
  - V3 (ACT-01) 요약 `readSeconds` 3480, `savedCount` 3 → 머리 "58분 읽고 문장 3개" / 요약 500 → 머리 비움, 카드는 그대로
  - V4 (ACT-01) 409 `NO_HIGHLIGHTS` → 경로 `[.summary("se_1")]` / 200 `finished` → 같음 / 409 `INVALID_STATE` → `[.review("se_1")]`. 대조군: 200 `proposed` → 경로 없음
  - V5 (ACT-07) 닫기 → 세션 화면 닫힘, 서재 문구 없음, finish 0번
  - V6 (ACT-01) 404 → 세션 화면 닫힘, 서재 문구 "독서를 찾지 못했어요" / 연결 실패 → "해보기를 불러오지 못했어요", 다시 해 보기에 200 → 카드
  - V7 (ACT-01) 409 `SUGGESTION_IN_PROGRESS` → "해보기를 만들고 있어요", 시간이 지나도 POST 합 1번 / 다시 해 보기 → POST 2번째
- 고르기와 저장 (ACT-02·03)
  - V8 (ACT-02) 카드 slot 1·3을 고름 → 버튼 "2개 저장" / slot 1을 다시 누름 → "1개 저장" / 모두 풂 → "저장" 꺼짐
  - V9 (ACT-02) slot 3, slot 1 순으로 고르고 저장 → finish 본문 `accept`가 `[{suggestionId: slot1}, {suggestionId: slot3}]`(slot 순), `content` 키 없음, `Idempotency-Key` 있음 → 201 → 경로 `[.summary]`
  - V10 (ACT-02) 넘기기 → finish 본문 `accept: []` → 201 → `[.summary]`
  - V11 (ACT-03) slot 2 고치기에 "  매일 10분 걷기  " 완료 → 카드 문구 "매일 10분 걷기", slot 2 고름 → 저장 → `accept`의 slot 2에 `content` "매일 10분 걷기" / 고치기에서 처음 문구 그대로 완료 → `content` 키 없음
  - V12 (ACT-03) `actionContentMaxLength` 5로 둠 → 6자째 들어가지 않음, 카운터 "5 / 5"(한글·이모지 섞인 5자도 5) / 공백만 → 완료 꺼짐
  - V13 (ACT-02) finish 연결 실패 → 띠 "저장하지 못했어요. 다시 해 주세요", 고름 그대로 / 다시 저장 → 같은 `Idempotency-Key`. 대조군: 실패 뒤 고름을 바꾸고 저장 → 다른 키
  - V14 (ACT-02) 응답 전 저장을 두 번 / 저장 뒤 넘기기 → finish 합 1번
  - V13b (ACT-03) finish 실패 뒤 slot 2를 고른 채 문구만 "A" → "B"로 고쳐 저장 → 새 `Idempotency-Key`. 대조군: 문구 그대로 다시 저장 → 같은 키
  - V14b (ACT-02) finish 응답 전 카드 누름, 고치기 완료 → 고른 것과 문구 그대로, finish 본문은 저장을 누른 때의 것
  - V15 (ACT-02) finish 422 `VALIDATION_FAILED` → POST 다시 1번, 고른 것 0개
  - V15b (ACT-02) finish 404 → 세션 화면 닫힘, 서재 문구 "독서를 찾지 못했어요" / finish 409 `SUGGESTION_IN_PROGRESS` → 띠 "해보기를 만들고 있어요. 잠시 뒤에 다시 해 주세요", 고름 그대로 / finish 500 → 띠 "저장하지 못했어요. 다시 해 주세요"
- 다시 제안 (ACT-02)
  - V16 (ACT-02) slot 1 고름(고친 문구 "A"), 다시 제안받기 → 본문 `keepIds: [slot1 id]` → 응답 slot 2·3 새 제안 → slot 1 카드 문구 "A"이고 고름 유지, slot 2·3은 새 문구이고 안 고름
  - V17 (ACT-02) `regenerationsLeft` 2 → "다시 제안받기 2번 남았어요. 고르지 않은 것만 바뀌어요" / 0 → 다시 제안받기 꺼짐, `maxRegenerations` 3이면 "다시 제안은 한 번 독서에 3번까지예요" / `maxRegenerations` 없음 → "다시 제안을 다 썼어요"
  - V18 (ACT-02) 카드 3개를 모두 고름 → 다시 제안받기 꺼짐. 대조군: 2개 고름 → 켜짐 / regenerate 409 `REGENERATE_LIMIT` → 꺼짐
  - V18b (ACT-02) regenerate 연결 실패 → 띠 "다시 제안하지 못했어요. 다시 해 주세요", 카드와 고른 것 그대로 / regenerate 422 `VALIDATION_FAILED` → POST 1번 더, 고른 것 0개
  - V19 (ACT-04) regenerate 503 → 카드 3개 문구 그대로, 띠 "다시 제안하지 못했어요. 잠시 뒤에 다시 해 주세요", 남은 횟수 그대로 / 응답 전 다시 제안받기 두 번 → regenerate 1번
- 서재 이어서 하기 (ACT-07)
  - V20 (ACT-07) 서재 pending의 action 줄(sessionId "se_q")을 누름 → `presentSession(.action("se_q"))`. 대조군: `.unknown` 줄 → 세션 화면 없음
  - V20b (ACT-07) 같은 세션의 S10을 닫고 다시 엶, POST가 같은 제안(slot 1~3)과 `regenerationsLeft` 1 → 카드 3개 같은 문구, "다시 제안받기 1번 남았어요…", 고른 것 0개. 대조군: 다시 연 POST가 바뀐 문구와 `regenerationsLeft` 0 → 바뀐 문구, 다시 제안받기 꺼짐
- 만들지 못함 (ACT-04)
  - V21 (ACT-04) 첫 POST 503 `ACTION_UNAVAILABLE` → "지금은 해보기를 만들지 못했어요"와 "다시 해 보기", "넘기기" / 다시 해 보기 → POST 2번째, 200이면 카드 / 넘기기 → `[.summary]`, finish 0번
- S11 요약 (ACT-05)
  - V22 (ACT-05) `.summary("se_1")` 화면 → `GET /sessions/se_1/summary` 1번, `GET /sessions/se_1` 뒤 `GET /books/{bookId}`, 책 제목 보임 / 책을 받지 못함 → 제목 줄 없음, 나머지 그대로
  - V23 (ACT-05) `readSeconds` 3480, `photoCount` 4, `savedCount` 3, `actions` 2개 → "오늘 먹은 문장 3개", "58분", "4장", "3개", "저장한 해보기" 머리 "2개"와 문구 2줄
  - V24 (ACT-05) `readSeconds` 59 → "1분 미만" / 60 → "1분" / 3600 → "1시간" / 3720 → "1시간 2분"
  - V25 (ACT-05) `savedCount` 0, `actions` [] → "오늘의 독서를 마쳤어요", 저장한 해보기 묶음 없음, "해보기 탭에서…" 없음
  - V26 (ACT-05) 요약 404 → 세션 화면 닫힘, 서재 문구 "독서를 찾지 못했어요" / 500 → "요약을 불러오지 못했어요", 확인 누름 → 세션 화면 닫힘
  - V26b (ACT-05) 요약 500 → "다시 해 보기" → summary 2번째, 200이면 "오늘 먹은 문장 N개". 실패 중에도 확인이 켜져 있음 / 다시 받은 요약이 `askNotification` true → 알림 묻기로 이어짐(`GET /me` 1번)
  - V27 (ACT-05) 확인 → 세션 화면 닫힘, 서재 문구 없음
- 알림 묻기 (ACT-06)
  - V28 (ACT-06) `askNotification` true, `GET /me` `reviewEnabled` false → 시트 보임, 시간 "오후 9:00"(`reviewTime` "21:00"). 대조군: `askNotification` false → 시트 없음, `GET /me` 0번, `PATCH` 0번
  - V29 (ACT-06) `askNotification` true, `reviewEnabled` true → 시트 없음, `PATCH` 본문 `{notificationAsked: true}`만
  - V29b (ACT-06) `askNotification` true, `GET /me` 500 / 연결 실패 → 시트 보임, 시간 "오후 9:00", 그때까지 `PATCH` 0번. 대조군: `GET /me` 200 `reviewEnabled` false, `reviewTime` "08:30" → 시트의 시간 "오전 8:30"
  - V30 (ACT-06) 권한 `notDetermined`, 가짜가 허락, 휠에서 오후 10:30 고르고 좋아요 → 권한 묻기 1번, 등록 1번, `PATCH` 본문 `reviewEnabled: true`, `reviewTime` "22:30", `timeZone` 기기 시간대, `notificationAsked: true` → 시트 닫힘
  - V31 (ACT-06) 권한 `notDetermined`, 가짜가 거절 → `PATCH` 본문 `{notificationAsked: true}`(`reviewEnabled` 키 없음), 등록 0번, 시트 닫힘, 안내 "기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요" / `denied` → 묻기 0번, 같은 결과. 대조군: `authorized` → 묻기 0번, 등록 1번, `reviewEnabled: true`
  - V32 (ACT-06) 좋아요 `PATCH` 500 → 시트 남음, "저장하지 못했어요. 다시 해 주세요" / 다시 좋아요 200 → 시트 닫힘, `PATCH` 합 2번
  - V33 (ACT-06) 나중에 → `PATCH {notificationAsked: true}` 1번, 권한 묻기 0번, 시트 닫힘 / 시트를 내림 → 같음 / 나중에 `PATCH` 500 → 다시 보내지 않음(합 1번), 시트 닫힘
  - V34 (ACT-06) `reviewTimeStepMinutes` 15 → 휠 분 칸 00·15·30·45, 안내 "15분 단위로 고를 수 있어요. 설정에서 언제든 바꿔요" / `reviewTime` "21:40", 단위 30 → 휠 오후 9:00
  - V35 (ACT-06) 응답 전 좋아요 두 번 → `PATCH` 1번 / 좋아요 응답 전 나중에 누름, 시트 내림 → `PATCH` 합 1번(`reviewEnabled: true` 본문 하나)
- 같이 쓰는 것 (SET-01 회귀)
  - V36 (SET-01) 꺼낸 권한 함수·휠로 바꾼 뒤에도 S17 알림 켜기가 권한 `notDetermined`·허락 → 묻기 1번, 등록 1번, `PATCH {reviewEnabled: true, timeZone}`이고 `notificationAsked` 키 없음
  - V37 (SET-01) `SettingsChange(hidePreview: true)` 본문 → `{hidePreview: true}`만 / `SettingsChange(notificationAsked: true)` → `{notificationAsked: true}`만
- 위험
  - V38 (ACT-01·03) 근거 문장 "기록은 생각을 다시 시작하게 한다", 고친 문구 "매일 10분 걷기"로 finish 201·500·연결 실패 각각 → 캡처한 로그와 오류 값의 `String(describing:)`에 두 글 없음. 대조군: 요청 본문에는 고친 문구가 있음

## Deferred

- S11 저장한 해보기의 근거 문장: 요약 응답에 없어 그리지 않는다. 캔버스 `v2-Summary`에서 지우자고 알리거나, 필요하면 서버 요약에 `sources`를 더하는 일을 따로 연다.
- S10 고치기 버튼: 시안에 없다. 캔버스 `v2-Action`에 더하자고 알린다.
- S10 불러오는 중, 409 진행 중, 에러, S11 0개 제목과 권한 안내 문구: 시안에 없다. 캔버스에 상태 보드를 더할지 정하지 않았다.
- 제안을 기다리는 시간(최대 10초)을 줄이는 미리 만들기: action-suggest Out of scope, `open-questions.md` 그대로.
