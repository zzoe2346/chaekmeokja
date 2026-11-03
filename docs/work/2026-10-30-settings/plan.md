# Plan: 설정과 데이터

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

> 옛 방식으로 머지했던 인수 테스트는 2026-11-03에 지웠다. 구현할 때 아래 증명을 참고해 다시 쓴다. 아래 증명은 옛 `acceptance/settings/REVIEW.md`를 링크 대상만 고쳐 그대로 옮겼다. 옛 흐름(검토표, `/spec-tests`)의 기록이라 용어가 지금과 다르다. 고치지 않고 `/design`으로 옮길 때 참고한다.

## 증명 (옛 acceptance/settings/REVIEW.md)

# settings 인수 테스트 검토표

기능 문서: docs/product/features/settings.md · API: docs/dev/api/settings.md (`POST /auth/logout`은 docs/dev/api/auth.md)

공통 준비: 로그인한 사용자는 auth 인수 테스트의 지원 코드(`support/AcceptanceTest.signUp`)로 API 로그인해 만든다. 이 단계는 애플 로그인만 있어(docs/product/features/auth.md "단계") 모든 사용자가 애플 사용자다(해석 13). 소셜 공급자는 가짜 공급자 서버(`support/FakeProviders`)가 흉내 내고, 이번에 애플 토큰 해지 API(`POST /auth/revoke`)를 더했다(해석 9). 테스트마다 새 사용자를 만든다.

## 대조표

| ID | 완료 기준(요약) | 테스트 | 확인하는 것(준비 → 요청 → 기대) | 경계값 | 표시 |
| --- | --- | --- | --- | --- | --- |
| SET-01 | 처음 값 | Set01ReviewNotificationTest | 가입 → `GET /me` → `settings`가 `reviewEnabled` false, `reviewTime` "21:00", `timeZone` "Asia/Seoul", `hidePreview` false | | 해석 1 |
| SET-01 | 알림을 켜고 시간을 바꾼다 | Set01ReviewNotificationTest | 가입 → `PATCH /me/settings` `{reviewEnabled: true, reviewTime: "08:30"}` → 200 → `GET /me`가 켜짐·"08:30", 시간대·미리보기 숨김은 그대로 | | 해석 2 |
| SET-01 | 알림을 끈다 | Set01ReviewNotificationTest | 켜고 "07:00" → `{reviewEnabled: false}`만 보냄 → 200 → 꺼짐, 시간은 "07:00" 그대로 | | 해석 2 |
| SET-01 | 시간은 30분 단위 | Set01ReviewNotificationTest | "00:00", "12:00", "23:30"을 차례로 보냄 → 각각 200, `GET /me`에 그 시간 | 00:00 / 23:30 | 해석 3 |
| SET-01 | 시간은 30분 단위 | Set01ReviewNotificationTest | "08:30"으로 맞춤 → "08:15", "08:29", "08:31", "23:59", "24:00", "0830" → 각각 422 `VALIDATION_FAILED`, 시간은 "08:30" 그대로 | 08:29·08:31 거절 / 24:00 거절 | 해석 3 |
| SET-01 | 시간대 | Set01ReviewNotificationTest | `{timeZone: "America/New_York"}` → 200 → 시간대가 바뀌고 `reviewTime`은 "21:00" 그대로 | | 해석 4 |
| SET-01 | 시간대 | Set01ReviewNotificationTest | `{timeZone: "Mars/Olympus"}` → 422 `VALIDATION_FAILED`, 시간대는 "Asia/Seoul" 그대로 | | 해석 4 |
| SET-01 | 보낸 칸만 바뀐다(동시에) | Set01ReviewNotificationTest | 칸 하나씩 보내는 PATCH 4개(`reviewEnabled`, `reviewTime` "06:30", `timeZone` "Europe/London", `hidePreview`)를 동시에 출발 → 모두 200 → `GET /me`에 네 칸이 다 바뀌어 있다. 새 사용자로 10번 반복 | 4개 동시 × 10 | 해석 5 |
| SET-01 | 로그인이 필요하다 | Set01ReviewNotificationTest | 토큰 없이, 발급하지 않은 토큰으로 `PATCH /me/settings` → 둘 다 401 `UNAUTHORIZED` | | |
| SET-02 | 미리보기 숨김을 켜고 끈다 | Set02HidePreviewTest | 알림 켜고 "22:30" → `{hidePreview: true}` → 200 → 숨김 켜짐, 알림 켜짐·"22:30" 그대로 → `{hidePreview: false}` → 200 → 숨김 꺼짐 | | 해석 2 |
| SET-03 | 공급자와 가린 이메일 | Set03AccountInfoTest | 애플(이메일 `reader-…@example.com`) 가입 → `GET /me` → 내 `id`, `providers` ["apple"], `emailMasked` "re***@example.com" | | 해석 6 |
| SET-03 | 가린 이메일(짧은 앞부분) | Set03AccountInfoTest | 이메일 `ab@<도메인>`인 애플 가입 → `emailMasked` "a***@<도메인>" | 2글자 a*** | 해석 6 |
| SET-03 | 가린 이메일(짧은 앞부분) | Set03AccountInfoTest | 이메일 `abc@<도메인>`인 애플 가입 → `emailMasked` "ab***@<도메인>" | 3글자 ab*** | 해석 6 |
| SET-03 | 이메일이 없으면 공급자만 | Set03AccountInfoTest | 이메일 없는 애플 가입 → `providers` ["apple"], `emailMasked` 키가 있고 값은 null | | |
| SET-04 | 로그아웃 때 기기 해제 | Set04LogoutDeviceTest | 기기 등록(2xx) → `DELETE /me/devices/{deviceId}` → 204 → 같은 기기 다시 해제 → 404 `NOT_FOUND` | | 해석 7 |
| SET-04 | 등록하지 않은 기기 | Set04LogoutDeviceTest | 등록한 적 없는 UUID 해제 → 404 `NOT_FOUND` | | 해석 7 |
| SET-04 | 다른 사용자의 기기 | Set04LogoutDeviceTest | A가 기기 등록 → B가 그 기기 해제 → 404 `NOT_FOUND` → A가 해제하면 204(남아 있었다) | | 해석 7 |
| SET-04 | 로그인이 필요하다 | Set04LogoutDeviceTest | 토큰 없이, 발급하지 않은 토큰으로 기기 해제와 기기 등록 → 모두 401 `UNAUTHORIZED` | | |
| P-DATA-01 | 요청 즉시 접근 차단 | Set05DeleteAccountTest | 가입 → `DELETE /me` `{confirm: "DELETE"}` → 202 → 그 액세스 토큰으로 `GET /me` 401 `UNAUTHORIZED`, 그 리프레시 토큰으로 갱신 401 `REFRESH_TOKEN_INVALID` | | 해석 8 |
| P-DATA-01 | 다른 기기도 바로 차단 | Set05DeleteAccountTest | 같은 사람 폰·태블릿 로그인 → 폰에서 삭제 202 → 태블릿 액세스 토큰 401 `UNAUTHORIZED`, 리프레시 토큰 401 `REFRESH_TOKEN_INVALID` | | 해석 8 |
| SET-05 | 같은 공급자로 다시 로그인하면 새 계정 | Set05DeleteAccountTest | 애플 가입, 알림·숨김 켬, 동의 기록 → 삭제 202 → 같은 애플 로그인 → 200, `isNewUser` true, 다른 id, 새 계정의 알림·숨김 false, `agreements` null | | |
| SET-05 | 애플 토큰 해지(D01) | Set05DeleteAccountTest | 애플 가입(코드 교환) → 삭제 202 → 가짜 애플이 그 사용자의 리프레시 토큰 해지 요청을 정확히 한 번 받았다(올바른 client_secret, `token_type_hint` refresh_token) | | 해석 9 |
| SET-05 | 두 번 확인(`confirm`) | Set05DeleteAccountTest | `confirm` 없이, `confirm` "delete" → 각각 422 `VALIDATION_FAILED` → `GET /me` 200(계정 그대로) | | 해석 10 |
| SET-05 | 사유 고르기 | Set05DeleteAccountTest | `reason.code` not_using·missing_feature·privacy·hard_to_use·other 각각 새 사용자로 → 202 → `GET /me` 401 `UNAUTHORIZED`(지워졌다) | | |
| SET-05 | 사유 한 줄 0~200자 | Set05DeleteAccountTest | `other` + text 0자, 200자 각각 → 202 → `GET /me` 401 `UNAUTHORIZED` | 200자 통과 | 해석 11 |
| SET-05 | 사유 검증 | Set05DeleteAccountTest | text 201자, code "bored" → 각각 422 `VALIDATION_FAILED` → `GET /me` 200(계정 그대로) | 201자 거절 | 해석 11 |
| SET-05 | 로그인이 필요하다 | Set05DeleteAccountTest | 토큰 없이, 발급하지 않은 토큰으로 `DELETE /me` → 둘 다 401 `UNAUTHORIZED` | | |

## 해석

### 해석 1 (SET-01 처음 값)
- 문서: "처음 가입한 계정의 `reviewEnabled`는 `false`"(D04), 알림 기본 시간 오후 9시(P-RVW-01). 처음 `timeZone`은 정해져 있지 않다
- 이렇게 옮김: 처음 `reviewTime`은 "21:00", `timeZone`은 "Asia/Seoul", `hidePreview`는 false
- 다른 해석: `timeZone`은 앱이 보내기 전까지 `null`(앱이 첫 실행 때 기기 시간대를 보낸다). 또는 `reviewTime`도 알림을 켤 때까지 `null`
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 2 (SET-01·02 PATCH 응답)
- 문서: 요청 모양("보낸 필드만 바뀜")만 있고 응답은 없다
- 이렇게 옮김: 성공은 200. 본문 모양은 확인하지 않고 `GET /me`로 바뀐 값을 본다
- 다른 해석: 204(본문 없음). 또는 200에 `GET /me`의 `settings`(또는 `GET /me` 전체)를 담는다고 여기서 고정한다
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 3 (SET-01 30분 단위)
- 문서: "`reviewTime`은 30분 단위". 형식이 틀리거나 단위가 아닐 때의 코드는 없다
- 이렇게 옮김: `"HH:mm"`(24시간, 두 자리)에 분이 00 또는 30만 받는다. 그 밖은 422 `VALIDATION_FAILED`("0830"처럼 형식이 틀린 것도 같다). 바뀌지 않는다
- 다른 해석: 형식이 틀린 것은 400 `BAD_REQUEST`, 단위만 틀린 것은 422. 또는 가까운 30분으로 맞춰 저장한다(08:15 → 08:30)
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 4 (SET-01 시간대)
- 문서: `timeZone: "Asia/Seoul"`을 바꿀 수 있다(conventions.md "시간대"). 검증 규칙은 없다
- 이렇게 옮김: IANA 시간대 이름만 받고, 모르는 이름은 422 `VALIDATION_FAILED`. 시간대를 바꿔도 `reviewTime`(현지 시각)은 그대로다
- 다른 해석: 시간대를 바꾸면 같은 순간이 되게 `reviewTime`을 바꿔 준다. `+09:00` 같은 오프셋도 받는다
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 5 (SET-01 동시에 오는 부분 수정)
- 문서: "보낸 필드만 바뀜", "`PATCH`는 보낸 필드만 바꾼다"(conventions.md). 동시에 올 때는 없다
- 이렇게 옮김: 서로 다른 칸을 보낸 PATCH가 동시에 와도 모두 반영된다(읽고-고치고-통째로 쓰기로 다른 칸을 옛 값으로 되돌리지 않는다)
- 다른 해석: 동시 요청은 마지막 것만 남아도 된다(앱이 한 화면에서 차례로 보내므로 겹치지 않는다고 본다). 그러면 이 테스트를 뺀다
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 6 (SET-03 이메일 가리기)
- 문서: 예시 `"tj***@icloud.com"`뿐이다. auth 검토표 해석 11이 정확한 규칙을 여기로 넘겼다
- 이렇게 옮김: `@` 앞의 앞 두 글자 + `***` + `@도메인`. 앞부분이 두 글자 이하면 첫 글자만 남긴다(`ab@x.com` → `a***@x.com`). 도메인은 가리지 않는다. 앞부분이 한 글자인 이메일(`a@x.com`)은 테스트하지 않았다(이 규칙이면 `a***@x.com`으로 앞부분이 다 드러난다. 필요하면 정한다)
- 다른 해석: 앞부분 길이와 상관없이 앞 두 글자(`ab***@x.com`, 이메일 전체가 드러난다). 또는 도메인도 일부 가린다(`tj***@ic***.com`)
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 7 (SET-04 기기 해제)
- 문서: "`PUT /me/devices/{deviceId}` · DELETE". DELETE 응답과 없는 기기일 때는 없다
- 이렇게 옮김: 해제는 204. 등록하지 않았거나 이미 해제한 기기, 다른 사용자의 기기는 404 `NOT_FOUND`(conventions.md "없거나 지운 리소스", 공통 "다른 사용자의 리소스 → 404"). 앱은 로그아웃 중 404를 무시하고 로그아웃을 이어 간다
- **문서와 어긋남**: conventions.md 에러 표는 "다른 사용자의 리소스"를 `403 FORBIDDEN`으로 적었다("있어서는 안 됨. 로그"). 인수 테스트 공통 검사(`support/ApiAssertions.expectHiddenFromOtherUser`)는 404로 둔다(있는지조차 알리지 않는다). `/me/devices`는 "내 기기" 범위라 남의 기기는 "내 것 중에 없음"으로 보는 404가 자연스럽다고 봤다. auth 해석 9(남의 리프레시 토큰으로 로그아웃)와 같은 질문이라 한 번에 정하고, 404로 정하면 conventions.md의 403 행을 고친다
- 다른 해석: 다른 사용자의 기기는 conventions.md대로 403 `FORBIDDEN`. 또는 없는 기기도 204(멱등, 로그아웃이 실패할 일이 없다). 그러면 "다시 해제", "등록하지 않은 기기" 테스트가 204로 바뀌고, "다른 사용자의 기기"는 남았는지 확인할 길이 없어진다
- 등록(`PUT`)의 성공 상태, 검증, 같은 기기를 다른 계정이 등록할 때(계정을 바꿔 로그인한 폰)는 reminder(RVW-01) 인수 테스트에서 정한다. 여기서는 2xx만 본다
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로. 다른 사용자의 리소스는 404로 정해 conventions.md 에러 표의 404·403 행을 고쳤다

### 해석 8 (P-DATA-01 즉시 접근 차단)
- 문서: "요청 즉시 접근 차단"(P-DATA-01), "즉시 모든 토큰을 폐기"(api/settings.md)
- 이렇게 옮김: 이미 발급한 **액세스 토큰도** 바로 401 `UNAUTHORIZED`(JWT라도 서버가 지운 계정인지 본다). 모든 기기의 리프레시 토큰은 401 `REFRESH_TOKEN_INVALID`
- 다른 해석: 액세스 토큰은 만료(최대 1시간)까지 둔다(auth 해석 7과 같은 생각). 그러면 차단은 리프레시 토큰만 보고, 액세스 토큰 단언을 뺀다. 또는 지운 계정의 액세스 토큰에 404 `NOT_FOUND`
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 9 (SET-05 애플 토큰 해지, 지원 코드와의 약속)
- 문서: "애플 계정이 연결돼 있으면 로그인 때 저장한 애플 리프레시 토큰으로 애플 토큰 해지 API를 부른다"(D01). 언제 부르는지(202 전·뒤), 실패하면 어떻게 하는지는 없다
- 이렇게 옮김: 가짜 공급자에 애플 `POST /auth/revoke`(form: `client_id`, `client_secret`, `token`, `token_type_hint=refresh_token`)를 더하고, 서버는 설정 `chaekmeokja.auth.apple.revoke-uri`를 읽는다(기본값은 실제 애플 주소). **202를 돌려주기 전에** 해지를 부른다(테스트가 202 직후에 확인한다)
- 다른 해석: 202 뒤에 뒤에서 부른다(완전 삭제 작업과 함께). 그러면 테스트가 몇 초 기다리며 확인해야 한다
- 테스트하지 않은 것: 애플 해지가 실패할 때(삭제는 그대로 202인지, 다시 시도하는지), 애플을 연결 공급자로 붙인 계정(계정 연결은 두 번째 공급자 단계, 해석 13), 애플이 아닌 계정은 해지를 부르지 않는지
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 10 (SET-05 confirm)
- 문서: "`confirm`을 받아야 지운다". 없거나 다를 때의 코드는 없다
- 이렇게 옮김: 정확히 `"DELETE"`(대문자)만 받고, 없거나 다르면 422 `VALIDATION_FAILED`, 지우지 않는다
- 다른 해석: 400 `BAD_REQUEST`. 또는 대소문자를 가리지 않는다
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 11 (SET-05 삭제 사유)
- 문서: "`reason`은 선택", "`code`는 다섯 가지 중 하나, `text`는 0~200자"
- 이렇게 옮김: 사유가 틀리면(201자, 모르는 code) 422 `VALIDATION_FAILED`이고 **계정도 지우지 않는다**. 글자 수는 한글 한 글자를 1자로 센다
- 다른 해석: 사유는 선택이니 틀린 사유는 버리고 계정은 지운다(202). 글자 수를 바이트로 센다
- `text`만 있고 `code`가 없는 사유, `code`가 `other`가 아닌데 `text`가 있는 사유는 테스트하지 않았다
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 12 (테스트하지 않은 것)
- HTTP로 볼 수 없거나 다른 기능 몫이라 테스트하지 않았다. 필요하면 기능 문서에 정하고 테스트를 더한다
  - SET-01 "바꾸면 다음 알림부터 적용": 알림 발송은 reminder(RVW-01) 인수 테스트에서 본다
  - SET-02 숨김을 켠 알림 문구: reminder(RVW-02)
  - `PATCH /me/settings`의 `notificationAsked`와 `GET /me`의 `onboarding`: action(ACT-06, D03) 인수 테스트에서 본다
  - P-DATA-01 "7일 안에 원본 사진까지 완전 삭제": 사진이 필요하고(session-capture) 뒤에서 도는 작업이라 HTTP로 볼 수 없다. 사유가 사용자 ID 없이 남는지(`ACCOUNT_DELETION_REASONS`)도 HTTP로 볼 수 없다
  - P-DATA-02 원본 사진 보관과 책 삭제 때 사진 삭제: library(LIB-05)와 session-capture 인수 테스트 몫
  - 같은 계정 `DELETE /me`가 동시에 두 번 올 때
  - SET-04의 `POST /auth/logout`(conventions.md가 SET-04로 묶음): auth 인수 테스트 `Auth02StayLoggedInTest`가 본다(auth 해석 9). 대조표에 넣지 않은 것은 검토표 검사가 "테스트" 칸의 클래스를 이 폴더에서만 찾기 때문
  - P-DATA-02는 서버 정책이지만 위의 이유로 대조표에 없다(빠뜨린 것이 아니다)
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로

### 해석 13 (이 단계는 애플만: 미룬 장면)
- 문서: auth 해석 2의 답으로 "이 단계는 애플 로그인만"(docs/product/features/auth.md "단계", docs/dev/roadmap.md 구현 순서 1). 계정 연결(AUTH-03, `POST /auth/link`)과 `409 ACCOUNT_EXISTS`는 두 번째 공급자 단계로 미뤘다
- 이렇게 옮김: 공급자가 둘 있어야 생기는 장면은 이 PR에서 빼고, 두 번째 공급자 단계에서 `/spec-tests settings`로 더한다
  - SET-03 "연결된 공급자 모두 보인다"(`providers`에 여럿)
  - SET-05 "지운 계정의 이메일로 다른 공급자 로그인이 와도 연결을 묻지 않는다"(D02)
  - SET-05 "연결했던 공급자로 로그인해도 새 계정"
- D02를 "같은 이메일, 다른 애플 ID"로 바꿔 남기지 않았다. 같은 공급자의 다른 ID는 이메일이 같아도 원래 묻지 않으므로(auth 해석 10) 이메일을 지웠는지와 상관없이 통과해, 아무것도 확인하지 못한다
- 다른 해석: 미룬 장면을 지금 `@Disabled`로 남겨 두고 단계가 오면 연다
- 사람의 답: (2026-11-02) 이렇게 옮긴 대로. 기능 문서 "단계"에 남겼다

## 앱 확인 대상

| ID | 무엇 | 서버 테스트로 못 하는 이유 |
| --- | --- | --- |
| SET-01 | 시간을 30분 단위로만 고르는 선택기, 기기 알림 권한이 꺼져 있으면 설정 앱으로 가는 안내 | 화면 구성과 iOS 권한 상태 |
| SET-03 | 공급자 아이콘과 가린 이메일, 이메일이 없으면 공급자만 | 화면 구성(서버는 `providers`·`emailMasked`만 준다) |
| SET-04 | 안 올라간 사진이 있으면 "올리는 중인 사진이 있어요"와 함께 로그아웃을 막고, 다 올라간 뒤 로그아웃. 로그아웃하면 기기 토큰·사진 캐시를 지우고 로그인 화면으로 | 서버는 검사하지 않는다(api/auth.md "logout"). 기기 저장소와 화면 이동 |
| SET-05 | 두 번 확인, 사유 고르기(건너뛸 수 있음)와 기타 한 줄 | 화면 흐름(서버는 `confirm`과 `reason`만 받는다) |
| SET-06 | 이용약관, 개인정보 처리방침, 문의하기 링크 | 앱 화면의 링크(서버 API 없음) |

## 코드까지 읽을 테스트

- 인증·권한: `Set05DeleteAccountTest`(계정 삭제 뒤 토큰 차단, 다시 가입), `Set04LogoutDeviceTest.otherUsersDeviceIsHidden`, 각 클래스의 로그인 필요 테스트
- 동시 요청: `Set01ReviewNotificationTest.concurrentPartialUpdatesDoNotOverwriteEachOther`
- 지원 코드(바뀜, auth도 함께 쓴다): `support/FakeProviders`의 애플 토큰 해지(`appleRevoke`, `revokedAppleUsers`, 설정 `chaekmeokja.auth.apple.revoke-uri`)와 `support/FakeProvidersTest.appleRevoke`
