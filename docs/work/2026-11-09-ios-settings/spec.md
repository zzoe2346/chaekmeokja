# Spec: 설정 화면과 로그아웃·계정 삭제

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-start-library](../2026-11-08-ios-start-library/spec.md)
depends: 2026-11-08-ios-start-library (AppModel, 로그아웃 경로, 서재 화면, MeAPI·AppConfigStore), 2026-11-09-ios-reading-session (업로드 큐의 안 올라간 사진 수와 비우기), 2026-11-08-ios-my-sentences (기기 ID, APNs 토큰, 기기 등록 RVW-01)
roadmap: none
linear: SEO-52
screens: v2-Settings, v2-SettingsBlocked, v2-TimePicker, v2-DeleteReason, v2-DeleteConfirm (캔버스 버전 1794114384-b0db)

## Design

API 계약은 바꾸지 않는다. 서버 코드도 바꾸지 않는다. 앱과 `APIClient` 패키지만 고친다.

### 놓는 곳

```
ios/Chaekmeokja/
├── App/          (고침) AppModel.logout(), AppModel.finishAccountDeletion()
└── Features/
    ├── Library/      (고침) 오른쪽 위 설정 버튼
    ├── Settings/     SettingsView(S17), SettingsModel, ReviewTimePicker, NotificationPermission
    └── AccountDelete/ DeleteReasonView, DeleteConfirm, AccountDeleteModel
ios/Packages/APIClient/Sources/APIClient/
├── Session/      APIService.discardTokens() (서버를 부르지 않고 저장소만 비우기)
└── Features/     MeAPI (고침) updateSettings(_:), deleteDevice(id:), deleteAccount(reason:)
```

- 화면 모델은 `Features/`의 프로토콜만 받는다(ADR 0030).
- 기기 ID와 기기 등록은 ④의 것을 쓴다. 이 폴더가 ④에서 쓰는 것: 이 기기의 `deviceId` 읽기, 권한이 허락된 뒤 등록 부르기. ④가 정한 이름을 따른다.
- 업로드 큐는 ②의 것을 쓴다. 이 폴더가 ②에서 쓰는 것: 안 올라간 사진 수, 큐 비우기. ②가 정한 이름을 따른다.
- 알림 권한(`UNUserNotificationCenter`)과 원격 알림 해제(`UIApplication.unregisterForRemoteNotifications`)는 프로토콜로 감싼다. 테스트는 가짜를 쓴다. ④가 이미 감쌌으면 그것을 쓴다.

### 들어가기

- ①의 서재 머리 오른쪽에 `gearshape` 버튼. 누르면 서재 탭 경로에 S17을 넣는다. 탭 바는 숨긴다.
- S17이 보이면 `GET /me`. 불러오는 중에는 뼈대, 실패하면 ①의 `v2-LoadError` 모양 "설정을 불러오지 못했어요" / "다시 해 보기".

### S17 설정 (`v2-Settings`)

| 칸 | 보이는 것 | 바꾸면 |
| --- | --- | --- |
| 복습 알림 | "복습 알림 받기" 토글(`reviewEnabled`) | 아래 "알림 켜기" |
|  | "알림 시간" 줄, 오른쪽 "오후 9:00"(`reviewTime`, 기기 표시는 12시간제 "오전/오후 h:mm") | 누르면 `v2-TimePicker`. `reviewEnabled`가 false면 줄이 흐리고 누르기 없음 |
|  | "알림에서 문장 숨기기" 토글(`hidePreview`)과 아래 설명 "켜면 알림에 문장 대신 “오늘의 문장이 도착했어요”만 보여요" | `PATCH {hidePreview}` |
| 계정 | 공급자 줄 "Apple로 로그인", 아래 `emailMasked`(null이면 줄 없음) | 없음 |
|  | "로그아웃" | 아래 "로그아웃" |
| 도움말 | "이용약관", "개인정보 처리방침", "문의하기" | Info.plist `TermsURL`, `PrivacyURL`(①), `SupportURL`을 연다 |
| 맨 아래 | 빨간 "계정 삭제", "버전 1.0.0"(`CFBundleShortVersionString`) | 아래 "계정 삭제" |

- 공급자 이름: `providers`의 `apple` → "Apple로 로그인". 다른 값은 그 값 그대로 "<값>로 로그인"(지금 서버는 `apple`만 준다).
- 바꾸기(`PATCH /me/settings`): 화면 값을 바로 바꾸고 요청한다. 요청은 차례로 하나씩 보낸다(앞 요청이 끝나야 다음). 200이면 응답의 `settings`로 화면 값을 맞춘다. 실패하면 그 칸을 서버가 마지막으로 확인한 값으로 되돌리고 띠(뒤에 기다리는 요청이 있으면 그 응답이 최종 값을 정한다) "바꾸지 못했어요. 다시 해 주세요". 422면 서버 `message`.
- 알림 켜기, 시간 바꾸기의 `PATCH`에는 기기 시간대 `timeZone`(`TimeZone.current.identifier`)을 함께 보낸다. 끄기와 미리보기에는 보내지 않는다.

### 알림 켜기와 권한 (SET-01)

```
토글 켬 ─→ 권한 상태
  notDetermined → 시스템 권한 묻기 ─ 허락 → ④ 등록 부르기 → PATCH {reviewEnabled: true, timeZone}
                                   └ 거절 → 토글 끔으로 되돌림, 띠 표시, PATCH 0번
  denied        → 토글 끔으로 되돌림, 띠 표시, PATCH 0번
  authorized·provisional → ④ 등록 부르기 → PATCH
토글 끔 ─→ PATCH {reviewEnabled: false} (권한·등록은 그대로)
```

- 띠(`v2-SettingsBlocked` 위쪽): "기기에서 알림이 꺼져 있어서 복습 알림을 보낼 수 없어요" + "설정 열기"(`UIApplication.openNotificationSettingsURLString`).
- S17이 보일 때와 앱이 앞으로 올 때 권한을 다시 본다. `reviewEnabled`가 true인데 `denied`면 띠를 보인다(토글은 서버 값 그대로).
- ④ 등록이 실패해도 `PATCH`는 보낸다. 등록 재시도는 ④의 규칙(토큰이 오면 등록)을 따른다.

### 알림 시간 (`v2-TimePicker`, SET-01)

- 오전·오후, 시(1~12), 분(0부터 `reviewTimeStepMinutes`씩, app-config)을 고르는 휠. 아래 "<step>분 단위로 고를 수 있어요".
- 처음 값은 지금 `reviewTime`. 지금 값이 단위에 맞지 않으면 그 시의 0분으로 보인다.
- 고르기를 끝내고 닫으면(뒤로) 바뀐 경우에만 `PATCH {reviewTime: "HH:mm", timeZone}`. 24시간 두 자리로 보낸다(오후 9:00 → "21:00", 오전 12:30 → "00:30").

### 로그아웃 (SET-04)

`AppModel.logout()`이 아래를 차례로 한다. 로그아웃을 부르는 곳은 ①대로 `AppModel` 하나다.

1. ② 큐의 안 올라간 사진 수가 1 이상이면 멈추고 `.blocked(count)`를 돌려준다. 서버 호출 0번.
2. ④의 `deviceId`가 있으면 `DELETE /me/devices/{deviceId}`. 204·404·연결 실패·5xx 모두 다음으로 간다.
3. `unregisterForRemoteNotifications()`를 부른다(서버 응답과 상관없이).
4. `APIService.logout()`(①·api-client: 실패하지 않는다).
5. 서재 캐시, 둔 `agreements`를 지우고 `.signIn`.

- S17의 "로그아웃" → 확인 시트 "로그아웃할까요?" / 빨간 "로그아웃" / "취소". 로그아웃 → `AppModel.logout()`.
- `.blocked(count)` → 알림(`v2-SettingsBlocked` 아래쪽) "올리는 중인 사진이 있어요" / "사진 N장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요." / "확인".
- `AuthEvent.loggedOut`(갱신 실패)에도 3을 한다. 2는 토큰이 없어 할 수 없다.
- 도는 동안 다시 누르면 무시한다(①의 "하나가 도는 동안 다른 것은 무시").

### 계정 삭제 (SET-05)

1. S17 "계정 삭제" → `DeleteReasonView`(`v2-DeleteReason`), 경로에 넣는다.
   - 안내 "계정을 지우면 남긴 문장, 찍은 사진, 해보기가 모두 지워지고 되돌릴 수 없어요."
   - "떠나는 이유를 알려 주시겠어요? (선택)" 아래 하나만 고르는 줄 다섯: "잘 안 쓰게 됐어요"(`not_using`), "필요한 기능이 없어요"(`missing_feature`), "개인정보가 걱정돼요"(`privacy`), "쓰기 어려워요"(`hard_to_use`), "기타"(`other`).
   - "기타"를 고르면 "기타 사유" 글 입력과 "N / <deletionReasonMaxLength>"(app-config, 글자 수). 최대를 넘게 입력할 수 없다.
   - 아래 "사유는 계정과 연결하지 않고 남겨요", "계속", "취소"(돌아가기).
2. "계속" → 확인(`v2-DeleteConfirm`) "계정을 지울까요?" / "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요." / "취소"·빨간 "삭제". ② 큐의 안 올라간 사진이 N장(1 이상)이면 본문 끝에 "올리지 않은 사진 N장도 지워져요."를 더한다.
3. "삭제" → `DELETE /me` 본문 `{ "confirm": "DELETE", "reason": { "code", "text" } }`.
   - 사유를 고르지 않았으면 `reason` 키가 없다. `other`가 아니면 `text`를 보내지 않는다. `other`의 `text`는 앞뒤 공백을 지우고, 비면 `text` 키가 없다.
   - 요청 중 "삭제"는 꺼지고 화면을 떠날 수 없다.
4. 202 → `AppModel.finishAccountDeletion()`: `APIService.discardTokens()`, ② 큐 비우기, 서재 캐시·둔 `agreements` 지우기, `unregisterForRemoteNotifications()`, `.signIn`. 서버를 더 부르지 않는다(`POST /auth/logout` 0번, 기기 해제 0번. 서버가 이미 기기를 지웠다).
5. 실패
   - 연결 실패·5xx → 확인 화면을 닫고 사유 화면에 남는다. 띠 "계정을 지우지 못했어요. 다시 해 주세요". 고른 사유는 그대로.
   - 422 → 서버 `message`, 사유 화면에 남는다.
   - `APIError.loggedOut`(이미 지운 계정에 다시 보낸 경우 등) → 지운 것으로 보고 4를 한다.

## Decisions

- 기기 등록과 기기 ID는 ④가 만들고 이 폴더는 권한 묻기와 해제만 더한다. ④ intent "Out of scope"와 맞춘다(사람이 정함). 그래서 depends에 ④를 적는다.
- 안 올라간 사진이 있으면 로그아웃을 막는다(사람이 정함, intent Q5). 막는 검사는 `AppModel.logout()` 안에 둔다. 화면에서만 막으면 다른 곳에서 부른 로그아웃이 사진을 잃는다. 그래서 depends에 ②를 적는다.
- 계정 삭제는 안 올라간 사진이 있어도 막지 않고, 확인 화면에 그 수를 알린 뒤 큐를 비운다(사람이 정함, intent Q6).
- 로그아웃·계정 삭제 뒤에는 S01로 간다. `DELETE /me`가 실패하면 S17 쪽에 남는다(사람이 정함, intent Q7).
- 연결이 없어도 로그아웃은 진행한다. 기기 해제가 실패해도 `unregisterForRemoteNotifications()`로 이 기기의 푸시 토큰을 무효로 만들어, 문장 미리보기가 든 복습 푸시가 로그아웃한 폰에 닿지 않게 한다. 버린 것: 연결이 없으면 로그아웃을 막기(비행기 모드에서 로그아웃할 수 없다). (위험: 데이터노출)
- `DELETE /me` 응답이 끊기면 지웠다고 보지 않고 S17 쪽에 남는다. 다시 누를 때 서버가 지운 계정이면 401 → 갱신 실패 → `APIError.loggedOut`이 오고, 그때 지운 것으로 처리한다. 버린 것: 끊기면 지웠다고 보고 기기 데이터를 지우기(계정이 남았는데 사용자는 지웠다고 믿는다). (위험: 인증)
- 계정 삭제 뒤에는 `APIService.logout()` 대신 새 `discardTokens()`를 부른다. 지운 계정의 리프레시 토큰으로 `POST /auth/logout`을 보내면 401·갱신 실패·`loggedOut` 이벤트가 잇따라 생긴다.
- `AuthEvent.loggedOut`에도 원격 알림을 해제한다. 같은 폰에 다른 계정으로 로그인하면 ④가 다시 등록한다. (위험: 데이터노출, 묻지 않음)
- 설정 바꾸기 요청은 차례로 하나씩 보낸다. 토글을 빨리 켰다 끄면 응답 순서가 뒤바뀌어 화면과 서버가 어긋날 수 있다. (위험: 동시성, 묻지 않음)
- 권한이 거절이면 `reviewEnabled: true`를 보내지 않는다. 서버가 켜져 있다고 믿고 닿지 않는 푸시를 보내게 하지 않는다.
- 알림 켜기·시간 바꾸기 때 기기 시간대를 함께 보낸다. 여행 등으로 시간대가 바뀐 사용자가 시간을 다시 고르면 그 시간대로 맞는다. 화면을 열 때 저절로 보내지 않는다(사용자가 바꾸지 않은 값을 바꾸지 않는다).
- 알림 시간 단위는 app-config `reviewTimeStepMinutes`에서 읽는다. 코드에 30을 두지 않는다(루트 CLAUDE.md "정책 숫자").
- 삭제 사유 글은 로그·이벤트에 남기지 않는다. 오류 값의 설명에도 넣지 않는다. (위험: 데이터노출, 묻지 않음)
- 로그아웃 확인 시트는 시안에 없지만 더한다. 버튼 하나로 바로 로그아웃되면 잘못 누른 사용자가 다시 로그인해야 한다.
- 문의는 Info.plist `SupportURL`(①의 `TermsURL`·`PrivacyURL`과 같은 방식). `mailto:`도 이 값으로 넣을 수 있다.
- 공급자 줄과 이메일: SET-03. 지금은 `apple` 하나다(user-settings Deferred "여러 공급자").
- 기능 ID는 SET-01~06을 쓴다. 서재의 설정 버튼은 S17로 가는 길이라 SET-03에 묶는다.
- Dependencies: none (UserNotifications는 시스템 프레임워크)

<!-- Verify 다시 보기(verify-reviewer): Missing 1·Weak 8 모두 받아들여 V2b·V8b·V11b·V12b·V13b·V20b·V23b를 더하고 V26·V27·V30을 고침 -->
<!-- 읽음: ①(ios-start-library) spec, ②(ios-reading-session) intent(커밋 전, 큐 수 공개), ④(ios-my-sentences) intent(커밋 전, 기기 등록), user-settings spec PATCH /me/settings·devices·DELETE /me·intent SET-01~06, api-client spec logout 규칙, openapi.yaml MeResponse·AppConfig policies(reviewTimeStepMinutes, deletionReasonMaxLength), conventions.md app-config, screens.md S17·이동, design-system.md 아이콘, risk.md, APIError.swift, ios/CLAUDE.md, 캔버스 보드 5장(버전 1794114384-b0db) -->

## Verify

- 들어가기와 보이기 (SET-03, SET-06)
  - V1 (SET-03) 서재의 설정 버튼 → 서재 경로 끝이 설정, `GET /me` 1번
  - V2 (SET-03) `GET /me` `providers ["apple"]`, `emailMasked` "ab***@icloud.com" → "Apple로 로그인"과 그 이메일 / `emailMasked` null → 이메일 줄 없음
  - V2b (SET-03) `providers ["google"]` → "google로 로그인"
  - V3 (SET-01·02) `reviewEnabled` true, `reviewTime` "21:00", `hidePreview` false → 토글 켬, "오후 9:00", 숨기기 꺼짐 / `reviewTime` "00:30" → "오전 12:30" / `reviewEnabled` false → 알림 시간 줄 누르기 없음
  - V4 (SET-06) 이용약관·개인정보 처리방침·문의하기 → 연 주소가 Info.plist `TermsURL`·`PrivacyURL`·`SupportURL`. 버전 줄이 `CFBundleShortVersionString`
  - V5 (SET-03) `GET /me` 연결 실패 → "설정을 불러오지 못했어요", 다시 해 보기에 200 → 설정
- 알림 켜기와 권한 (SET-01)
  - V6 (SET-01) 권한 `notDetermined`, 토글 켬, 가짜가 허락 → 권한 묻기 1번, ④ 등록 1번, `PATCH` 본문 `reviewEnabled: true`와 `timeZone`이 기기 시간대
  - V7 (SET-01) 권한 `notDetermined`, 가짜가 거절 → 토글 끔, 띠 "기기에서 알림이 꺼져 있어서 복습 알림을 보낼 수 없어요", `PATCH` 0번, 등록 0번 / 권한 `denied`에서 켬 → 묻기 0번, 같은 결과. 대조군: `authorized`에서 켬 → 묻기 0번, 등록 1번, `PATCH` 1번
  - V8 (SET-01) 토글 끔 → `PATCH {reviewEnabled: false}`, `timeZone` 키 없음, 등록·해제 0번
  - V8b (SET-01) 권한 `authorized`, ④ 등록 가짜가 실패, 토글 켬 → `PATCH` 1번(`reviewEnabled: true`, `timeZone`), 토글 켬 유지. 대조군: 권한 `denied` → `PATCH` 0번
  - V9 (SET-01) `reviewEnabled` true, 권한 `denied`로 S17이 보임 → 띠 있음, 토글 켬 그대로 / 앱이 앞으로 오고 권한이 `authorized`로 바뀜 → 띠 없음
  - V10 (SET-01) `PATCH` 500 → 토글이 앞 값, 띠 "바꾸지 못했어요. 다시 해 주세요" / 422 → 서버 `message`
  - V11 (SET-01·02) 응답 전 숨기기를 켬·끔·켬 → `PATCH` 3번이 차례로(앞 응답 뒤 다음 요청), 마지막 화면 값이 마지막 응답의 `hidePreview`
  - V11b (SET-02) 숨기기 켬·끔 연속, 첫 `PATCH` 500, 둘째 200 → `PATCH` 2번이 차례로, 최종 화면 값은 둘째 응답의 `hidePreview`, 실패 띠 1번
- 알림 시간 (SET-01)
  - V12 (SET-01) `reviewTimeStepMinutes` 30 → 분 칸 00·30 / 15로 둠 → 00·15·30·45. 오후 10:30 고르고 닫음 → `PATCH` 본문 `reviewTime` "22:30"과 `timeZone` / 오전 12:00 → "00:00" / 바꾸지 않고 닫음 → `PATCH` 0번
  - V12b (SET-01) 오후 12:30 고르고 닫음 → `reviewTime` "12:30" / 오전 12:30 → "00:30"
  - V13 (SET-01) 지금 값 "21:10", 단위 30 → 휠이 오후 9:00
  - V13b (SET-01) 지금 값 "21:40", 단위 30 → 휠이 오후 9:00(오후 9:30도 10:00도 아님)
- 미리보기 (SET-02)
  - V14 (SET-02) 숨기기 켬 → `PATCH {hidePreview: true}`, 다른 키 없음
- 로그아웃 (SET-04)
  - V15 (SET-04) 큐에 안 올라간 사진 2장, 로그아웃 확인 → 알림 "사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요.", 기기 해제 0번, `POST /auth/logout` 0번, 원격 알림 해제 0번, 토큰 그대로, 상태 `.main`. 대조군: 0장 → 기기 해제 1번, 원격 알림 해제 1번, `POST /auth/logout` 1번, 토큰 없음, `.signIn`
  - V16 (SET-04) `deviceId` "D1" → `DELETE /me/devices/D1`. 응답 404 / 연결 실패 / 500 → 셋 다 원격 알림 해제 1번, 토큰 없음, `.signIn` / `deviceId` 없음 → 기기 해제 0번, 나머지 같음
  - V17 (SET-04) 순서: 기기 해제가 `POST /auth/logout`보다 먼저(해제 요청의 인증 헤더가 지우기 전 토큰)
  - V18 (SET-04) 로그아웃 뒤 서재 캐시 파일 없음, 둔 `agreements` 없음
  - V19 (SET-04) 로그아웃이 도는 동안 한 번 더 부름 → 기기 해제 합 1번, `POST /auth/logout` 합 1번
  - V20 (SET-04) `AuthEvent.loggedOut` → 원격 알림 해제 1번, 기기 해제 0번
  - V20b (SET-04) `AuthEvent.loggedOut` → 상태 `.signIn`, 서재 캐시 없음
  - V21 (SET-04) 확인 시트에서 취소 → 서버 호출 0번, `.main`
- 계정 삭제 (SET-05)
  - V22 (SET-05) 사유 고르지 않고 계속·삭제 → `DELETE /me` 본문 `{confirm: "DELETE"}`, `reason` 키 없음
  - V23 (SET-05) "개인정보가 걱정돼요" → 본문 `reason {code: "privacy"}`, `text` 키 없음 / "기타"에 "  너무 바빠요  " → `{code: "other", text: "너무 바빠요"}` / "기타"에 공백만 → `{code: "other"}`
  - V23b (SET-05) "기타"에 "abc" 입력 뒤 "개인정보가 걱정돼요"로 바꾸고 삭제 → `reason {code: "privacy"}`, `text` 키 없음
  - V24 (SET-05) `deletionReasonMaxLength` 5로 둠 → 6자째는 들어가지 않음, 카운터 "5 / 5". 한글 5자와 이모지 섞인 5자 → 둘 다 5로 셈
  - V25 (SET-05) 큐에 안 올라간 사진 3장 → 확인 본문 끝 "올리지 않은 사진 3장도 지워져요." / 0장 → 그 문장 없음
  - V26 (SET-05) 큐에 안 올라간 사진 3장, 202 → 토큰 없음, 큐 0장, 서재 캐시 없음, 둔 `agreements` 없음, 원격 알림 해제 1번, `.signIn`. `POST /auth/logout` 0번, 기기 해제 0번
  - V27 (SET-05) 연결 실패 / 500 → `.main` 그대로, 사유 화면에 띠 "계정을 지우지 못했어요. 다시 해 주세요", 고른 사유 그대로, 토큰 그대로, 큐 3장 그대로 / 422 → 서버 `message`
  - V28 (SET-05) `DELETE /me`가 `APIError.loggedOut` → V26과 같은 정리, `.signIn`
  - V29 (SET-05) 응답 전 "삭제"를 두 번 → `DELETE /me` 1번. 확인 화면에서 취소 → 0번
- 위험
  - V30 (SET-05) 사유 글 "너무 바빠요"로 삭제 202·500·422 각각 → 캡처한 로그와 오류 값의 `String(describing:)`에 "너무 바빠요" 없음. 대조군: 요청 본문에는 있음

## Deferred

- `SupportURL`의 실제 주소: ①의 `TermsURL`·`PrivacyURL`과 함께 출시 전 채운다.
- 로그아웃 확인 시트: 시안에 없다. 캔버스 보드에 더하자고 알린다.
- 로그아웃 때 해제하지 못한 서버의 기기 행: 남는다. 푸시는 무효 토큰으로 실패한다. 서버가 APNs의 무효 토큰 응답으로 행을 지우는 것은 reminder 쪽 일이다.
- 여러 공급자 줄: user-settings Deferred와 같다.
- ②·④의 공개 이름(큐 수, 큐 비우기, 기기 ID, 등록): 두 폴더 spec이 아직 커밋 전이다. 그 이름을 따른다.
