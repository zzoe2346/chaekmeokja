# Spec: 설정과 데이터

intent: [intent.md](intent.md) · 기준: [`conventions.md`](../../common/conventions.md), [`data-model.md`](../../common/data-model.md)

새로: SET-01, SET-02, SET-03, SET-04, SET-05, SET-06, P-DATA-01, P-DATA-02

> 2026-10-30 기획을 옮긴 것이다([ADR 0024](../../dev/decisions/0024-work-folders.md)). 아래 두 절은 옛 `docs/product/features/settings.md`와 `docs/dev/api/settings.md`를 링크 대상만 고쳐 그대로 옮겼다.

## 요구사항 (옛 product/features/settings.md)

# 설정과 데이터

알림 설정, 계정 관리, 계정 삭제와 데이터 보관.

- 개발 문서: [`dev/api/settings.md`](spec.md)
- ID와 표기 규칙: [`README.md`](../README.md)

## 사용자 스토리와 완료 기준

| ID | 화면 | 사용자 스토리 | 완료 기준 |
| --- | --- | --- | --- |
| SET-01 | S17 | 사용자는 복습 알림을 켜고 끄고 시간을 바꾼다 | 시간은 30분 단위로 고른다. 바꾸면 다음 알림부터 적용된다. 기기 알림 권한이 꺼져 있으면 설정 앱으로 가는 안내를 보여 준다 |
| SET-02 | S17 | 사용자는 알림 미리보기 숨김을 켠다 | RVW-02와 같다 |
| SET-03 | S17 | 사용자는 로그인한 계정과 연결된 공급자를 본다 | 공급자 아이콘과 이메일(가려서)이 보인다. 이메일이 없는 계정은 공급자만 보인다(AUTH-03) |
| SET-04 | S17 | 사용자는 로그아웃할 수 있다 | 아직 안 올라간 사진이 있으면 "올리는 중인 사진이 있어요"를 보여 주고, 모두 올라간 뒤에 로그아웃할 수 있다(사진을 버리고 로그아웃하는 길은 두지 않는다, CAP-05). 로그아웃하면 기기의 토큰과 사진 캐시를 정리하고 로그인 화면으로 간다 |
| SET-05 | S17 | 사용자는 계정을 삭제할 수 있다 | 두 번 확인한 뒤 계정과 모든 사진·문장·액션을 지운다. 확인 단계에서 삭제 사유를 선택으로 묻는다(고르기 몇 개 + 기타 한 줄, 건너뛸 수 있음). 사유는 계정과 연결하지 않고 익명으로 남긴다. 애플 로그인은 토큰 해지도 함께 한다(P-DATA-01). 삭제를 요청한 뒤 같은 공급자로 다시 로그인하면 새 계정으로 가입된다(남은 데이터는 뒤에서 지워진다) |
| SET-06 | S17 | 사용자는 문의와 약관을 볼 수 있다 | 이용약관, 개인정보 처리방침, 문의하기 링크가 있다 |

## 단계

- 첫 단계는 애플 로그인만 있다([`auth.md`](../2026-10-30-auth/spec.md) "단계"). 공급자가 둘 이상일 때만 생기는 장면은 두 번째 공급자를 붙이는 단계에서 확인한다: SET-03의 "연결된 공급자 여럿", SET-05의 "지운 계정의 이메일로 다른 공급자 로그인이 와도 연결을 묻지 않는다"(D02)와 "연결했던 공급자로 로그인해도 새 계정".

## 서버 규칙 (정함, 2026-11-02)

인수 테스트를 만들며 문서에 없던 것을 정했다. API 모양은 [`dev/api/settings.md`](spec.md)에 있다.

- 처음 가입한 계정의 알림 설정은 꺼짐, 시간 21:00(P-RVW-01), 시간대 Asia/Seoul, 미리보기 숨김 꺼짐이다(SET-01, SET-02).
- 알림 시간은 30분 단위(분이 00 또는 30)만 받는다. 맞추어 주지 않고 거절한다. 시간대를 바꿔도 알림 시간(현지 시각)은 그대로다(SET-01).
- 설정의 서로 다른 칸을 동시에 바꿔도 모두 반영된다(SET-01, SET-02).
- 이메일은 `@` 앞의 앞 두 글자만 남기고 가린다(`tj***@icloud.com`). 앞부분이 두 글자 이하면 첫 글자만 남긴다. 도메인은 가리지 않는다(SET-03).
- 로그아웃 때 기기 해제는 등록한 내 기기만 된다. 없거나 이미 해제한 기기, 다른 사용자의 기기는 "없음"으로 답한다(SET-04).
- 계정 삭제는 확인 값(`DELETE`)이 정확히 와야 한다. 사유가 틀리면(201자 이상, 목록에 없는 사유) 계정도 지우지 않는다. 애플 토큰 해지는 삭제 요청에 답하기 전에 부른다(SET-05).

## 정책

숫자는 초안이며 개발하며 실제 데이터로 조정한다. 바꾸면 이 표를 먼저 고친다.

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-DATA-01 | 계정 삭제 | 요청 즉시 접근 차단(이미 나간 액세스 토큰도 바로 막고, 모든 기기의 리프레시 토큰을 끊는다, 정함 2026-11-02), 7일 안에 원본 사진까지 완전 삭제 | 실수로 지운 경우를 위한 유예는 두지 않는다. 기간은 법적 검토 후 확정 |
| P-DATA-02 | 원본 사진 보관 | 계정이 있는 동안 보관. 사용자가 책을 지우면(LIB-05) 그 책의 사진도 함께 지운다 | 문장 상세에서 원본을 보여 주기 때문. 저장 비용은 개발 설계 때 다시 본다 |

## 설계 (옛 dev/api/settings.md)

# 계정·설정 API

- 기획 문서: [`product/features/settings.md`](spec.md)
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
