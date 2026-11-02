# 계정·설정 API

- 기획 문서: [`product/features/settings.md`](../../product/features/settings.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)

## GET /me · PATCH /me/settings

```json
// GET /me 200
{
  "id": "us_4kd9...", "providers": ["apple", "kakao"], "emailMasked": "tj***@icloud.com",
  "settings": { "reviewEnabled": true, "reviewTime": "21:00", "timeZone": "Asia/Seoul", "hidePreview": false },
  "onboarding": { "notificationAsked": true },
  "agreements": { "ageConfirmedAt": "2026-10-24T01:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
}

// PATCH /me/settings 요청(보낸 필드만 바뀜)
{ "reviewTime": "08:30", "hidePreview": true }
```

- `PATCH /me/settings` 성공은 `200`. 바뀐 값은 `GET /me`로 확인한다.
- 처음 가입한 계정의 `settings`는 `{ "reviewEnabled": false, "reviewTime": "21:00", "timeZone": "Asia/Seoul", "hidePreview": false }`.
- `reviewTime`은 30분 단위(SET-01): `"HH:mm"`(24시간, 두 자리)에 분이 `00`·`30`만. 그 밖(`"08:15"`, `"24:00"`, `"0830"`)은 `422 VALIDATION_FAILED`이고 바뀌지 않는다. `reviewTime`은 `timeZone`의 현지 시각이라 시간대를 바꿔도 그대로다. `timeZone`은 IANA 이름만 받고, 모르는 이름은 `422 VALIDATION_FAILED`.
- 서로 다른 칸을 보낸 `PATCH`가 동시에 와도 모두 반영된다(다른 칸을 옛 값으로 되돌리지 않는다).
- 알림을 물어본 뒤에는 "좋아요"든 "나중에"든 `PATCH /me/settings`에 `notificationAsked: true`를 함께 보내 다시 묻지 않는다(ACT-06, 결정 D03). 예: "좋아요"면 `{ "reviewEnabled": true, "reviewTime": "21:00", "notificationAsked": true }`, "나중에"면 `{ "notificationAsked": true }`.
- 처음 가입한 계정의 `reviewEnabled`는 `false`다. 알림을 묻기 전에는 알림이 가지 않는다(결정 D04).
- `emailMasked`는 이메일이 없는 계정이면 `null`이고, 앱은 공급자만 보여 준다(SET-03, P-AUTH-02). 있으면 `@` 앞의 앞 두 글자 + `***` + `@도메인`. 앞부분이 두 글자 이하면 첫 글자만 남긴다(`ab@x.com` → `a***@x.com`).
- `agreements`가 `null`이면 아직 나이 확인·약관 고지를 거치지 않은 것이다. 앱은 그 화면(AUTH-04)부터 보여 준다.

## POST /me/agreements

첫 가입 직후 나이 확인·약관 고지 화면에서 부른다(AUTH-04).

```json
// 요청
{ "ageConfirmed": true, "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
// 200: GET /me의 agreements와 같은 모양
```

- `ageConfirmed`가 `true`가 아니면 `422 VALIDATION_FAILED`. 서버가 확인 시각을 기록한다. 약관이 바뀌면 새 버전으로 다시 부를 수 있다(덮어쓰지 않고 이력으로 남김).
- MVP에서는 앱이 이 화면을 지나야 다음으로 가게 막고, 서버는 기록만 한다(다른 API를 막지 않는다). 따로 받아야 할 동의 항목이 생기면 필드를 더한다(법적 검토 뒤, `docs/open-questions.md`).

## DELETE /me

`{ "confirm": "DELETE", "reason": { "code": "not_using", "text": "..." } }`. `confirm`을 받아야 지운다. `reason`은 선택(SET-05). `code`는 `not_using`·`missing_feature`·`privacy`·`hard_to_use`·`other` 중 하나, `text`는 0\~200자. 사유는 사용자 ID 없이 `ACCOUNT_DELETION_REASONS`에 따로 남긴다. 즉시 모든 토큰을 폐기하고 공급자 연결(`auth_providers`)과 이메일(`users.email`)도 바로 지운 뒤 `202`를 돌려주며(같은 공급자로 다시 로그인하면 새 계정이 되고, 같은 이메일로 다른 공급자 로그인이 와도 계정 연결 안내가 뜨지 않는다, 결정 D02), 사진·문장·해보기·이벤트의 완전 삭제는 뒤에서 7일 안에 끝낸다. 애플 계정이 연결돼 있으면 로그인 때 저장한 애플 리프레시 토큰으로 애플 토큰 해지 API를 부른다(P-DATA-01, 결정 D01).

- `confirm`은 정확히 `"DELETE"`. 없거나 다르면 `422 VALIDATION_FAILED`이고 지우지 않는다. `reason`이 틀리면(`text` 201자 이상, 목록에 없는 `code`)도 `422 VALIDATION_FAILED`이고 지우지 않는다. 글자 수는 한글 한 글자를 1자로 센다.
- `202` 뒤에는 이미 발급한 액세스 토큰도 `401 UNAUTHORIZED`, 모든 기기의 리프레시 토큰은 `401 REFRESH_TOKEN_INVALID`.
- 애플 토큰 해지(`POST https://appleid.apple.com/auth/revoke`, `token_type_hint=refresh_token`)는 `202`를 돌려주기 전에 부른다. 서버 설정 `chaekmeokja.auth.apple.revoke-uri`로 주소를 바꿀 수 있다(인수 테스트가 가짜 애플로 돌린다).

## PUT /me/devices/{deviceId} · DELETE

`deviceId`는 앱이 처음 설치 때 만든 UUID. `{ "platform": "ios", "pushToken": "a1b2...", "appVersion": "1.0.0" }`. 토큰이 바뀌면 같은 경로로 다시 보낸다(덮어쓰기).

- `DELETE`는 `204`. 등록하지 않았거나 이미 해제한 기기, 다른 사용자의 기기는 `404 NOT_FOUND`(있는지 알리지 않는다). 앱은 로그아웃 중 `404`를 무시하고 로그아웃을 이어 간다(SET-04).
