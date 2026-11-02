# 인증 API

- 기획 문서: [`product/features/auth.md`](../../product/features/auth.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)

## POST /auth/{provider}/login

앱이 각 공급자 SDK로 받은 토큰을 보내면, 서버가 공급자에 검증한 뒤 책먹자 토큰을 돌려줍니다. 애플은 `identityToken`(JWT)과 `authorizationCode`, 카카오·네이버는 `accessToken`, 구글은 `idToken`을 보냅니다. 애플의 `authorizationCode`는 5분 안에 한 번만 쓸 수 있어서, 서버가 로그인 때 바로 애플 토큰 API로 교환하고 받은 리프레시 토큰을 암호화해 저장합니다. 계정 삭제 때 이 토큰으로 애플 토큰을 해지합니다(SET-05, 결정 D01).

```json
// 요청
{ "token": "eyJraWQiOi...", "authorizationCode": "c1a2...", "nonce": "9f2c..." }

// 200 응답
{
  "accessToken": "eyJ...", "refreshToken": "rt_...", "expiresIn": 3600,
  "isNewUser": true,
  "user": { "id": "us_4kd9...", "providers": ["apple"], "emailMasked": "tj***@icloud.com" }
}
```

- 처음 로그인이면 계정을 만들고 `isNewUser: true`. 앱은 나이 확인·약관 고지(AUTH-04, `POST /me/agreements`)를 거쳐 서재로 간다. 온보딩 화면은 없다.
- 계정은 `(provider, provider_user_id)`로 찾는다. 이메일은 없을 수 있고(카카오 선택 동의 등), 계정 연결 질문에만 쓴다(P-AUTH-02). 이때 `user.emailMasked`는 `null`.
- 같은 이메일로 다른 공급자 계정이 이미 있으면 `409 ACCOUNT_EXISTS` + `details: { "existingProvider": "kakao", "linkToken": "lk_..." }`. `linkToken`은 10분 유효. 공급자가 이메일을 주지 않았거나 겹치는 이메일이 없으면(애플 대리 주소 포함) 묻지 않고 새 계정을 만든다.
- 사용자가 연결을 거절하면 앱은 로그인을 취소하고 로그인 화면으로 돌아간다. 서버는 아무것도 만들지 않으며 `linkToken`은 만료로 버려진다(AUTH-03).
- 공급자 토큰 검증 실패는 `401 PROVIDER_TOKEN_INVALID`.
- 애플 `nonce`는 앱이 만든 원래 값을 보낸다. 애플 요청과 identityToken의 `nonce`에는 그 SHA-256 16진수가 들어가고, 서버가 해시해 비교한다. `authorizationCode` 교환이 실패하면 로그인도 `401 PROVIDER_TOKEN_INVALID`이고 계정을 만들지 않는다.
- `token`이나 애플 `authorizationCode`가 없으면 `422 VALIDATION_FAILED`.
- 같은 사람의 첫 로그인이 동시에 와도 모두 `200`, 계정 하나, `isNewUser: true`는 한 번.
- 첫 단계는 `apple`만 실제로 검증한다(기획 문서 "단계"). 다른 `provider`와 `POST /auth/link`는 그 공급자를 붙이는 단계에서 만든다.

## POST /auth/link

`{ "linkToken": "lk_...", "existingProviderToken": "..." }`. 기존 공급자로 한 번 더 로그인해 본인임을 확인한 뒤 새 공급자를 같은 계정에 붙입니다. 응답은 login과 같습니다. 이메일만 같다고 묻지 않고 붙이지 않는 것은 계정 탈취를 막기 위해서입니다.

## POST /auth/refresh · POST /auth/logout

- refresh: `{ "refreshToken": "rt_..." }` → `200 { "accessToken": "eyJ...", "refreshToken": "rt_...", "expiresIn": 3600 }`(login 응답에서 `isNewUser`·`user`를 뺀 모양). 쓴 리프레시 토큰은 즉시 폐기하고, 폐기된 토큰이 다시 오면 그 계정의 리프레시 토큰을 모든 기기에서 끊는다(탈취 감지, 액세스 토큰은 만료까지 둔다). 같은 토큰이 동시에 오면 하나만 성공하고, 동시에 진 요청은 탈취로 치지 않는다(이긴 쪽 새 토큰은 그대로). 실패는 `401 REFRESH_TOKEN_INVALID` → 앱은 로그인 화면으로. 토큰은 발급 후 딱 유효 기간이 되면 만료한다(P-AUTH-01).
- logout: 본문 `{ "refreshToken": "rt_..." }`, 액세스 토큰이 필요하다(없으면 `401 UNAUTHORIZED`). 그 리프레시 토큰을 폐기하고 `204`. 내 토큰이 아니면 아무것도 끊지 않고 `204`. 로그아웃한 토큰이 다시 와도 탈취로 치지 않는다. 앱은 이 전에 `DELETE /me/devices/{deviceId}`를 부른다. 기기에 안 올라간 사진이 있으면 앱이 다 올라갈 때까지 로그아웃을 막는다(SET-04). 서버는 검사하지 않는다.
