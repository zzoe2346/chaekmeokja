# 계정·설정 API

- 기획 문서: [`product/features/settings.md`](../../product/features/settings.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](conventions.md)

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

- `reviewTime`은 30분 단위(SET-01). 알림을 물어본 뒤에는 "좋아요"든 "나중에"든 `notificationAsked: true`로 바꿔 다시 묻지 않는다(ACT-06).
- `emailMasked`는 이메일이 없는 계정이면 `null`이고, 앱은 공급자만 보여 준다(SET-03, P-AUTH-02).
- `agreements`가 `null`이면 아직 나이 확인·약관 고지를 거치지 않은 것이다. 앱은 그 화면(AUTH-04)부터 보여 준다.

## POST /me/agreements

첫 가입 직후 나이 확인·약관 고지 화면에서 부른다(AUTH-04).

```json
// 요청
{ "ageConfirmed": true, "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
// 200: GET /me의 agreements와 같은 모양
```

- `ageConfirmed`가 `true`가 아니면 `422 VALIDATION_FAILED`. 서버가 확인 시각을 기록한다. 약관이 바뀌면 새 버전으로 다시 부를 수 있다(덮어쓰지 않고 이력으로 남김).
- MVP에서는 앱이 이 화면을 지나야 다음으로 가게 막고, 서버는 기록만 한다(다른 API를 막지 않는다). 따로 받아야 할 동의 항목이 생기면 필드를 더한다(법적 검토 뒤, `product/open-questions.md`).

## DELETE /me

`{ "confirm": "DELETE", "reason": { "code": "not_using", "text": "..." } }`. `confirm`을 받아야 지운다. `reason`은 선택(SET-05). `code`는 `not_using`·`missing_feature`·`privacy`·`hard_to_use`·`other` 중 하나, `text`는 0\~200자. 사유는 사용자 ID 없이 `ACCOUNT_DELETION_REASONS`에 따로 남긴다. 즉시 모든 토큰을 폐기하고 `202`를 돌려주며, 사진·문장·해보기·이벤트의 완전 삭제는 뒤에서 7일 안에 끝낸다. 애플 계정이 연결돼 있으면 애플 토큰 해지 API도 부른다(P-DATA-01).

## PUT /me/devices/{deviceId} · DELETE

`deviceId`는 앱이 처음 설치 때 만든 UUID. `{ "platform": "ios", "pushToken": "a1b2...", "appVersion": "1.0.0" }`. 토큰이 바뀌면 같은 경로로 다시 보낸다(덮어쓰기).
