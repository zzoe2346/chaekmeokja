# auth 인수 테스트 검토표

기능 문서: docs/product/features/auth.md · API: docs/dev/api/auth.md (`GET /me`·`POST /me/agreements`는 docs/dev/api/settings.md)

공통 준비: 소셜 공급자는 가짜 공급자 서버(`support/FakeProviders`)가 흉내 낸다. 서버는 진짜 검증(서명, 발급자, 대상, 만료, nonce, 애플 코드 교환)을 그대로 돌린다(해석 2). 시간은 테스트 시계(`support/TestClock`)로 움직이고 테스트마다 2026-11-02T00:00:00Z에서 시작한다. 테스트마다 새 공급자 사용자를 만들어 서로 겹치지 않는다.

## 대조표

| ID | 완료 기준(요약) | 테스트 | 확인하는 것(준비 → 요청 → 기대) | 경계값 | 표시 |
| --- | --- | --- | --- | --- | --- |
| AUTH-01 | 처음 로그인하면 계정이 만들어진다 | Auth01LoginTest | 애플·카카오·구글·네이버 각각 새 사용자 → 로그인 → 200, `isNewUser` true, 액세스·리프레시 토큰 있음, `expiresIn` 3600, `user.id`가 `us_`로 시작, `user.providers`가 그 공급자 하나 | | |
| AUTH-01 | 같은 공급자로 다시 로그인하면 기존 계정 | Auth01LoginTest | 공급자 4개 각각 로그인 → 같은 사람이 다시 로그인 → 200, 같은 `user.id`, `isNewUser` false | | |
| AUTH-01 | 받은 토큰으로 로그인 상태가 된다 | Auth01LoginTest | 네이버 로그인 → 받은 액세스 토큰으로 `GET /me` → 200, 같은 id, `providers` ["naver"] | | |
| AUTH-01 | 이메일은 가려서 내려준다 | Auth01LoginTest | 이메일 있는 구글 사용자 로그인 → `user.emailMasked`가 비어 있지 않은 문자열이고 이메일 전문과 다르다 | | 해석 14 |
| AUTH-01 | 애플 코드는 로그인 때 바로 교환 | Auth01LoginTest | 애플 로그인 → 200, 가짜 애플이 그 `authorizationCode`를 올바른 client_secret으로 교환받았다 | | 해석 2 |
| AUTH-01 | 애플 코드 교환 실패 | Auth01LoginTest | 애플이 발급하지 않은 코드로 로그인 → 401 `PROVIDER_TOKEN_INVALID` → 정상 코드로 다시 로그인하면 `isNewUser` true(앞의 실패로 계정이 생기지 않음) | | 해석 4 |
| AUTH-01 | 공급자 토큰 검증 실패 | Auth01LoginTest | 애플: 다른 키 서명 / 10분 전 만료 / 다른 앱(aud) / nonce 불일치, 구글: 다른 키 서명 / 만료 / 다른 앱 → 각각 401 `PROVIDER_TOKEN_INVALID` | | 해석 3 |
| AUTH-01 | 공급자 토큰 검증 실패 | Auth01LoginTest | 카카오·네이버가 모르는 액세스 토큰 → 401 `PROVIDER_TOKEN_INVALID`. 카카오 토큰을 네이버 로그인에 보냄 → 401 `PROVIDER_TOKEN_INVALID` | | |
| AUTH-01 | 필수 값 없음 | Auth01LoginTest | 공급자 4개 각각 `token` 없이 로그인 → 422 `VALIDATION_FAILED`. 애플에서 `authorizationCode` 없이 → 422 `VALIDATION_FAILED` | | 해석 5 |
| AUTH-01 | 같은 계정 첫 로그인이 동시에 | Auth01LoginTest | 같은 카카오 새 사용자로 로그인 5번을 동시에 출발 → 모두 200, `user.id` 하나, `isNewUser` true는 정확히 한 번 | 5개 동시 | 해석 6 |
| AUTH-01 | 로그인이 필요한 `GET /me` | Auth01LoginTest | 토큰 없이, 그리고 책먹자가 발급하지 않은 토큰으로 `GET /me` → 둘 다 401 `UNAUTHORIZED` | | |
| AUTH-02 | 토큰 갱신 | Auth02StayLoggedInTest | 가입 → `POST /auth/refresh` → 200, 리프레시 토큰이 새 값, `expiresIn` 3600, 새 액세스 토큰으로 `GET /me` 200 같은 id | | |
| AUTH-02 | 쓴 리프레시 토큰은 즉시 폐기 | Auth02StayLoggedInTest | 갱신 한 번 → 같은 리프레시 토큰으로 다시 갱신 → 401 `REFRESH_TOKEN_INVALID` | | |
| AUTH-02 | 폐기된 토큰이 다시 오면 계정 토큰을 모두 끊음 | Auth02StayLoggedInTest | 같은 사람이 폰·태블릿 두 번 로그인 → 폰 토큰 갱신 → 쓴 폰 토큰 다시 갱신(401 `REFRESH_TOKEN_INVALID`) → 폰의 새 토큰, 태블릿 토큰도 각각 401 `REFRESH_TOKEN_INVALID` | | 해석 7 |
| AUTH-02 | 모르는 리프레시 토큰 | Auth02StayLoggedInTest | 발급한 적 없는 값으로 갱신 → 401 `REFRESH_TOKEN_INVALID` | | |
| AUTH-02 | 같은 리프레시 토큰 갱신이 동시에 | Auth02StayLoggedInTest | 같은 리프레시 토큰으로 갱신 5번을 동시에 출발 → 200은 정확히 하나, 나머지 4개는 401 `REFRESH_TOKEN_INVALID` | 5개 동시 | 해석 8 |
| AUTH-02 | 로그아웃 전까지 로그인 상태 | Auth02StayLoggedInTest | 가입 → `POST /auth/logout`(본문에 리프레시 토큰) → 204 → 그 리프레시 토큰으로 갱신 → 401 `REFRESH_TOKEN_INVALID` | | 해석 9 |
| AUTH-02 | 로그아웃은 그 기기만 | Auth02StayLoggedInTest | 같은 사람 폰·태블릿 로그인 → 폰 로그아웃(204) → 폰 토큰으로 갱신 401 `REFRESH_TOKEN_INVALID` → 태블릿 토큰 갱신은 200 | | 해석 9 |
| AUTH-02 | 다른 사용자의 토큰 | Auth02StayLoggedInTest | 나와 다른 사용자 가입 → 내 토큰으로 로그인한 채 다른 사용자의 리프레시 토큰으로 로그아웃 → 204 → 다른 사용자 토큰 갱신은 200(끊기지 않음) | | 해석 9 |
| AUTH-02 | 로그인이 필요한 로그아웃 | Auth02StayLoggedInTest | 토큰 없이, 발급하지 않은 토큰으로 로그아웃 → 둘 다 401 `UNAUTHORIZED` | | 해석 9 |
| P-AUTH-01 | 액세스 토큰 1시간 | PAuth01TokenLifetimeTest | 가입 → 59분 59초 뒤 `GET /me` 200 / 다른 가입 → 딱 1시간 뒤 401 `UNAUTHORIZED` | 59:59 통과 / 1:00:00 만료 | 해석 1 |
| P-AUTH-01 | 갱신한 액세스 토큰도 1시간 | PAuth01TokenLifetimeTest | 가입 → 50분 뒤 갱신 → 그로부터 59분 59초 `GET /me` 200 → 1초 더 401 `UNAUTHORIZED` | 갱신 기준 59:59 / 1:00:00 | 해석 1 |
| P-AUTH-01 | 리프레시 토큰 30일 | PAuth01TokenLifetimeTest | 가입 → 29일 23:59:59 뒤 갱신 200 / 다른 가입 → 딱 30일 뒤 갱신 401 `REFRESH_TOKEN_INVALID` | 30일-1초 통과 / 30일 만료 | 해석 1 |
| P-AUTH-01 | 쓸 때마다 새 30일 | PAuth01TokenLifetimeTest | 가입 → 29일 뒤 갱신 → 그로부터 30일-1초 뒤 새 토큰으로 갱신 200 → 그 토큰은 다시 30일 뒤 401 `REFRESH_TOKEN_INVALID` | 갱신 기준 30일-1초 / 30일 | 해석 1 |
| P-AUTH-02 | 공급자 + 공급자 사용자 ID로 구분 | PAuth02AccountIdentityTest | 카카오 가입 → 같은 카카오 ID인데 공급자 쪽 이메일만 바뀐 채 로그인 → 200 같은 계정, `isNewUser` false | | |
| P-AUTH-02 | 같은 공급자, 다른 ID | PAuth02AccountIdentityTest | 카카오 가입 → 다른 카카오 ID, 같은 이메일로 로그인 → 묻지 않고 200, 새 계정(`isNewUser` true, 다른 id) | | 해석 13 |
| P-AUTH-02 | 이메일은 없을 수 있다 | PAuth02AccountIdentityTest | 이메일을 주지 않는 카카오 사용자 로그인 → 200 가입, `user.emailMasked` 키가 있고 값은 null | | |
| AUTH-03 | 같은 이메일, 다른 공급자면 연결을 묻는다 | Auth03LinkAccountTest | 카카오(이메일 E) 가입 → 구글(E) 로그인 → 409 `ACCOUNT_EXISTS`, `details.existingProvider` "kakao", `details.linkToken`이 `lk_`로 시작 | | |
| AUTH-03 | 공급자를 가리지 않는다 | Auth03LinkAccountTest | 네이버(이메일 E) 가입 → 대리 주소가 아닌 이메일 E를 주는 애플 로그인 → 409 `ACCOUNT_EXISTS`, `details.existingProvider` "naver", `linkToken`이 `lk_`로 시작 | | |
| AUTH-03 | 거절하면 아무것도 만들지 않는다 | Auth03LinkAccountTest | 위 409 뒤 link를 부르지 않고 같은 구글로 다시 로그인 → 다시 409 `ACCOUNT_EXISTS` | | |
| AUTH-03 | 동의하면 같은 계정에 공급자 추가 | Auth03LinkAccountTest | 409로 받은 linkToken + 카카오로 다시 받은 토큰으로 `POST /auth/link` → 200, `isNewUser` false, 토큰들과 `expiresIn` 3600, `user.id`가 카카오 계정, `providers`가 kakao·google(순서 무관), `user.emailMasked` 키가 있다 | | 해석 11 |
| AUTH-03 | 연결한 뒤 새 공급자로 로그인 | Auth03LinkAccountTest | 연결 → 구글로 로그인 → 200, 카카오 계정 id, `isNewUser` false | | |
| AUTH-03 | 이메일만 같은 다른 사람은 붙지 않는다 | Auth03LinkAccountTest | 카카오(E) 가입, 다른 카카오 사용자도 가입 → 구글(E) 409 → 다른 카카오 사용자 토큰으로 link → 401 `PROVIDER_TOKEN_INVALID` → 구글 로그인은 여전히 409 `ACCOUNT_EXISTS` | | 해석 10 |
| AUTH-03 | 기존 공급자 토큰 검증 실패 | Auth03LinkAccountTest | 카카오가 모르는 토큰으로 link → 401 `PROVIDER_TOKEN_INVALID` | | |
| AUTH-03 | linkToken 10분 | Auth03LinkAccountTest | 409 → 9분 59초 뒤 link 200 / 다른 장면 → 딱 10분 뒤 link 401 `PROVIDER_TOKEN_INVALID` | 9:59 통과 / 10:00 만료 | 해석 1, 해석 10 |
| AUTH-03 | linkToken은 한 번 | Auth03LinkAccountTest | link 200 → 같은 linkToken으로 다시 link → 401 `PROVIDER_TOKEN_INVALID` | | 해석 10 |
| AUTH-03 | 모르는 linkToken | Auth03LinkAccountTest | 발급한 적 없는 `lk_` 값으로 link → 401 `PROVIDER_TOKEN_INVALID` | | 해석 10 |
| AUTH-03 | 같은 linkToken 연결이 동시에 | Auth03LinkAccountTest | 같은 linkToken으로 link 2번을 동시에 출발 → 상태가 200 하나, 401 하나, 401의 code는 `PROVIDER_TOKEN_INVALID` | 2개 동시 | 해석 10 |
| AUTH-03 | 이메일이 없으면 묻지 않는다 | Auth03LinkAccountTest | 구글 가입 → 이메일 없는 카카오 로그인 → 200, `isNewUser` true, 다른 id | | |
| AUTH-03 | 애플 대리 주소면 묻지 않는다 | Auth03LinkAccountTest | 카카오 가입 → 애플 대리 주소(`@privaterelay.appleid.com`) 사용자 로그인 → 200, `isNewUser` true, `providers` ["apple"] | | |
| AUTH-03 | 겹치는 이메일이 없으면 묻지 않는다 | Auth03LinkAccountTest | 카카오 가입 → 다른 이메일의 구글 로그인 → 200, `isNewUser` true | | |
| AUTH-04 | 첫 가입 직후는 고지 전 | Auth04AgreementsTest | 가입 → `GET /me` → `agreements` 키가 있고 값은 null | | |
| AUTH-04 | 확인 시각과 버전을 남긴다 | Auth04AgreementsTest | 가입 → 3분 5초 뒤 `POST /me/agreements`(`ageConfirmed` true, 약관 2026-10-01, 처리방침 2026-10-15) → 200, `ageConfirmedAt` "2026-11-02T00:03:05Z", 두 버전이 각자 칸에 그대로, `GET /me`의 `agreements`가 응답과 같다 | | 해석 15 |
| AUTH-04 | 확인해야 한다 | Auth04AgreementsTest | `ageConfirmed` false → 422 `VALIDATION_FAILED`, `GET /me`의 `agreements`는 여전히 null | | |
| AUTH-04 | 확인해야 한다 | Auth04AgreementsTest | `ageConfirmed` 없이 → 422 `VALIDATION_FAILED` | | |
| AUTH-04 | 버전이 필요하다 | Auth04AgreementsTest | `termsVersion` 없이, `privacyVersion` 없이 → 각각 422 `VALIDATION_FAILED` | | 해석 15 |
| AUTH-04 | 약관이 바뀌면 다시 부른다 | Auth04AgreementsTest | 약관 2026-10-01·처리방침 2026-10-15로 확인 → 40일 뒤 다시 로그인해 약관만 2026-12-01로 확인 → 200 → `GET /me`가 약관 2026-12-01, 처리방침 2026-10-15, "2026-12-12T00:00:00Z" | | 해석 15 |
| AUTH-04 | 로그인이 필요하다 | Auth04AgreementsTest | 토큰 없이, 발급하지 않은 토큰으로 `POST /me/agreements` → 둘 다 401 `UNAUTHORIZED` | | |

## 해석

### 해석 1 (P-AUTH-01, AUTH-03)
- 문서: "액세스 1시간, 리프레시 30일"(P-AUTH-01), "`linkToken`은 10분 유효"(api/auth.md)
- 이렇게 옮김: 발급 후 **딱 그 시간이 되는 순간** 만료된다(1시간 0초면 401). 시계 오차 여유(clock skew)는 두지 않는다. 테스트 시계라 초 단위로 정확히 맞춘다
- 다른 해석: 그 시간을 **넘긴 뒤**에 만료(1시간 1초부터 401). 또는 JWT 라이브러리 기본값처럼 60초 여유를 둔다(그러면 1시간 0초 테스트를 1시간 1분으로 옮겨야 한다)
- 사람의 답: (머지 전에 채운다)

### 해석 2 (AUTH-01 전체, 구현과의 약속)
- 문서: 서버가 공급자에 토큰을 검증한다(api/auth.md). 로드맵은 "애플만 실제로, 카카오·구글·네이버는 틀만"(roadmap.md 구현 순서 1)
- 이렇게 옮김: 실제 공급자 대신 가짜 공급자 HTTP 서버를 띄우고, 서버가 공급자에 묻는 주소를 설정으로 돌린다. 구현은 아래 설정 이름을 읽어야 한다(기본값은 실제 공급자 주소). 공급자 응답 모양은 각 공식 문서대로 흉내 낸다(애플 JWKS·`/auth/token`, 구글 JWKS, 카카오 `/v2/user/me`, 네이버 `/v1/nid/me`). **그래서 네 공급자 모두 실제 검증을 구현해야 이 테스트가 통과한다**
  - `chaekmeokja.auth.apple.{client-id, team-id, key-id, private-key, jwks-uri, token-uri}`(`private-key`는 .p8과 같은 PKCS#8 PEM 문자열)
  - `chaekmeokja.auth.google.{client-id, jwks-uri}`, `chaekmeokja.auth.kakao.user-info-uri`, `chaekmeokja.auth.naver.user-info-uri`
  - 발급자(iss)는 실제 값 그대로(`https://appleid.apple.com`, `https://accounts.google.com`)
- 다른 해석: (가) 로드맵대로 카카오·구글·네이버는 틀만 두고, 그 공급자 테스트는 실제 검증을 붙일 때까지 pending으로 남긴다(AUTH-01 구현 PR이 애플 테스트만 태그를 뗀다. 연결 테스트는 카카오·구글을 쓰므로 AUTH-03도 남는다). (나) 테스트가 `ProviderTokenVerifier` 빈을 가짜로 바꾼다(검증 코드가 인수 테스트에서 돌지 않는다)
- 사람의 답: (머지 전에 채운다)

### 해석 3 (AUTH-01 애플 nonce)
- 문서: 요청에 `"nonce": "9f2c..."`가 있다. 어떻게 비교하는지는 없다
- 이렇게 옮김: 앱은 **원래 nonce**를 보내고, 애플 identityToken의 `nonce` 클레임은 그 SHA-256 16진수다(애플 예제 방식). 서버는 해시해 비교하고 다르면 401 `PROVIDER_TOKEN_INVALID`. 구글은 nonce를 보지 않는다
- 다른 해석: 앱이 해시한 값을 보내고 서버는 그대로 비교한다. 또는 구글 idToken에도 nonce를 넣어 확인한다
- 사람의 답: (머지 전에 채운다)

### 해석 4 (AUTH-01 애플 코드 교환 실패)
- 문서: 서버가 로그인 때 `authorizationCode`를 바로 교환해 리프레시 토큰을 저장한다. 교환이 실패할 때는 없다
- 이렇게 옮김: 교환이 실패하면 로그인 실패로 보고 401 `PROVIDER_TOKEN_INVALID`, 계정도 만들지 않는다(계정 삭제 때 애플 토큰을 해지할 수 없는 계정이 생기지 않게)
- 다른 해석: identityToken이 맞으면 로그인은 성공시키고 교환만 나중에 다시 한다. 또는 애플 쪽 장애로 보고 5xx
- 사람의 답: (머지 전에 채운다)

### 해석 5 (AUTH-01 필수 값)
- 문서: 요청 칸만 있고, 칸이 빠졌을 때의 코드는 없다. conventions.md는 "필수값 위반 → 422 `VALIDATION_FAILED`"
- 이렇게 옮김: `token`이 없거나, 애플인데 `authorizationCode`가 없으면 422 `VALIDATION_FAILED`. 애플 `nonce`가 빠진 경우는 테스트하지 않았다
- 다른 해석: 토큰이 없으니 검증 실패로 401 `PROVIDER_TOKEN_INVALID`. 또는 400 `BAD_REQUEST`
- 사람의 답: (머지 전에 채운다)

### 해석 6 (AUTH-01 동시 첫 로그인)
- 문서: 계정은 `(provider, provider_user_id)` 유일 키로 찾는다(P-AUTH-02). 동시에 올 때는 없다
- 이렇게 옮김: 앱이 재시도로 같은 로그인을 겹쳐 보내도 모두 200, 계정은 하나, `isNewUser` true는 한 번뿐(나머지는 기존 계정으로 로그인)
- 다른 해석: 진 쪽은 에러(409 등)를 받고 앱이 다시 로그인한다. 또는 `isNewUser`가 여러 번 true여도 된다
- 사람의 답: (머지 전에 채운다)

### 해석 7 (AUTH-02 탈취 감지)
- 문서: "폐기된 토큰이 다시 오면 그 계정의 토큰을 모두 끊는다"
- 이렇게 옮김: 그 계정의 **리프레시 토큰을 모두**(다른 기기 것 포함) 끊는다. 이미 발급한 액세스 토큰은 확인하지 않았다(JWT라 만료까지 쓸 수 있다고 본다)
- 다른 해석: 그 토큰에서 갈라진 갱신 사슬(같은 기기)만 끊는다. 또는 액세스 토큰까지 바로 막는다
- 사람의 답: (머지 전에 채운다)

### 해석 8 (AUTH-02 동시 갱신)
- 문서: 쓴 리프레시 토큰은 즉시 폐기. 동시에 올 때는 없다
- 이렇게 옮김: 같은 토큰으로 동시에 와도 성공은 하나, 나머지는 401 `REFRESH_TOKEN_INVALID`. 진 쪽 요청이 해석 7의 "다시 온 폐기 토큰"으로 쳐져 이긴 쪽의 새 토큰까지 끊기는지는 확인하지 않는다(앱 재시도와 탈취를 서버가 구분할 수 없다)
- 다른 해석: 짧은 유예(예: 몇 초) 동안 같은 토큰이 다시 오면 같은 결과를 돌려준다(앱 재시도를 봐준다)
- 사람의 답: (머지 전에 채운다)

### 해석 9 (AUTH-02 로그아웃)
- 문서: "logout: 리프레시 토큰을 폐기하고 `204`". 본문과 인증은 적혀 있지 않다. conventions.md는 "인증이 필요 없는 건 로그인·갱신뿐"
- 이렇게 옮김: 본문은 refresh와 같은 `{ "refreshToken": "rt_..." }`, 액세스 토큰이 필요하다(없으면 401 `UNAUTHORIZED`). 내 토큰이 아닌 리프레시 토큰을 보내면 204를 주고 아무것도 끊지 않는다. 로그아웃으로 폐기한 토큰이 다시 와도 탈취로 치지 않는다(다른 기기는 그대로)
- 다른 해석: 다른 사용자의 토큰이면 404 `NOT_FOUND`(공통 "다른 사용자 리소스 → 404"). 로그아웃은 액세스 토큰이 만료돼도 할 수 있게 인증 없이 받는다. 로그아웃한 토큰이 다시 오면 탈취로 보고 모두 끊는다
- 사람의 답: (머지 전에 채운다)

### 해석 10 (AUTH-03 연결 실패 코드)
- 문서: "`linkToken`은 10분 유효", "기존 공급자로 한 번 더 로그인해 본인임을 확인". 실패할 때 코드는 없다
- 이렇게 옮김: 기존 공급자 토큰이 다른 사람 것이거나 검증 실패, `linkToken`이 만료·이미 씀·모르는 값이면 모두 401 `PROVIDER_TOKEN_INVALID`(앱은 "다시 로그인"). 같은 `linkToken`이 동시에 오면 하나만 성공
- 기존 공급자가 아닌 공급자의 토큰(예: 기존이 카카오인데 구글 토큰)을 보내는 경우는 테스트하지 않았다. 서버는 `linkToken`으로 기존 공급자를 알고 그 공급자로만 검증한다고 본다
- 다른 해석: 다른 사람 토큰은 403 `FORBIDDEN`. `linkToken` 문제는 404 `NOT_FOUND`나 409 `INVALID_STATE`. 또는 새 코드(`LINK_TOKEN_INVALID`, API 계약 변경)
- 사람의 답: (머지 전에 채운다)

### 해석 11 (AUTH-03 link 인증)
- 문서: conventions.md "인증이 필요 없는 건 로그인·갱신뿐"인데 `/auth/link`는 로그인 도중이라 책먹자 토큰이 없다
- 이렇게 옮김: `/auth/link`는 인증 없이 받는다(테스트가 토큰 없이 부른다). conventions.md 문구에 link도 넣어야 한다
- 다른 해석: 없음(로그인 전이라 토큰이 있을 수 없다). 문구만 고칠지 묻는 것
- 사람의 답: (머지 전에 채운다)

### 해석 12 (AUTH-03 기존 공급자가 애플일 때)
- 문서: link 본문은 `{ linkToken, existingProviderToken }`뿐이다
- 이렇게 옮김: 기존 공급자가 애플인 연결은 테스트하지 않았다. 애플 identityToken은 nonce와 함께 확인해야 하는데 본문에 칸이 없다(가짜 공급자는 identityToken만 준다)
- 다른 해석: link 본문에 `nonce`(와 `authorizationCode`)를 더한다(API 계약 변경). 또는 애플은 nonce 없이 서명·대상·만료만 본다
- 사람의 답: (머지 전에 채운다)

### 해석 13 (P-AUTH-02 같은 공급자, 같은 이메일)
- 문서: "같은 이메일로 **다른 공급자** 계정이 이미 있으면 409"
- 이렇게 옮김: 같은 공급자의 다른 사용자 ID가 같은 이메일로 오면 묻지 않고 새 계정
- 다른 해석: 공급자와 상관없이 이메일이 겹치면 묻는다
- 사람의 답: (머지 전에 채운다)

### 해석 14 (AUTH-01 emailMasked)
- 문서: 예시 `"tj***@icloud.com"`만 있고 가리는 규칙은 없다
- 이렇게 옮김: 비어 있지 않고 이메일 전문과 다르다는 것만 확인한다. 정확한 규칙(앞 두 글자 + `***` + 도메인)은 SET-03(settings) 몫으로 둔다
- 다른 해석: 예시대로 "앞 두 글자 + *** + @도메인"을 여기서 고정한다
- 사람의 답: (머지 전에 채운다)

### 해석 15 (AUTH-04)
- 문서: "`ageConfirmed`가 `true`가 아니면 422", "서버가 확인 시각을 기록", "새 버전으로 다시 부를 수 있다(이력으로 남김)"
- 이렇게 옮김: 버전 둘 중 하나라도 없으면 422 `VALIDATION_FAILED`. `ageConfirmedAt`은 서버 시각, 초 단위 UTC 문자열(`...Z`). 다시 부르면 `GET /me`는 가장 최근 기록을 보여 준다. 이력이 쌓이는지는 API로 볼 수 없어 확인하지 않았다
- 다른 해석: 버전은 선택값이다. 또는 `GET /me`가 처음 확인 시각을 계속 보여 준다
- 사람의 답: (머지 전에 채운다)

### 해석 16 (테스트하지 않은 것)
- 문서에 없거나 HTTP로 볼 수 없어 테스트하지 않았다. 필요하면 기능 문서에 정하고 테스트를 더한다
  - 공급자가 이메일을 "확인 안 됨"(구글 `email_verified` false, 카카오 `is_email_verified` false)으로 주면 연결 질문에 쓰는지(계정 탈취와 관련)
  - 이메일 대소문자를 같게 보는지(`TJ@x.com`과 `tj@x.com`)
  - 카카오 액세스 토큰이 우리 앱에 발급된 것인지 확인하는지(`/v1/user/access_token_info`의 app_id)
  - 애플 리프레시 토큰을 암호화해 저장하는지(D01, 계정 삭제 SET-05 때 해지 호출로 간접 확인)
  - 지원하지 않는 공급자 경로(`/auth/facebook/login`)의 응답 코드
- 사람의 답: (머지 전에 채운다)

## 앱 확인 대상

| ID | 무엇 | 서버 테스트로 못 하는 이유 |
| --- | --- | --- |
| AUTH-01 | 첫 로그인 뒤 나이 확인·약관 고지를 거쳐 서재로 이동, 이메일 직접 가입 화면이 없다 | 화면 이동과 화면 구성 |
| AUTH-02 | 앱을 다시 열어도 로그인 상태, 401 `UNAUTHORIZED`면 사용자 모르게 갱신 후 한 번 재시도, 갱신 실패 때만 로그인 화면 | 앱의 토큰 저장과 재시도 동작 |
| AUTH-03 | "이미 ○○로 가입한 계정이에요" 안내와 연결 질문, 거절하면 로그인 취소 후 "○○로 로그인해 주세요"와 함께 로그인 화면 | 화면 문구와 흐름(서버는 `existingProvider`만 준다) |
| AUTH-04 | 첫 로그인 직후 한 화면에 "만 14세 이상이에요" 확인과 약관·처리방침(국외 이전 포함) 링크, 확인해야 서재로 간다 | 화면 구성과 이동(서버는 다른 API를 막지 않는다) |

## 코드까지 읽을 테스트

- 인증·권한: `Auth01LoginTest`, `Auth02StayLoggedInTest`, `Auth03LinkAccountTest`, `Auth04AgreementsTest`, `PAuth01TokenLifetimeTest`, `PAuth02AccountIdentityTest`(auth 전체가 인증이다)
- 동시 요청: `Auth01LoginTest.concurrentFirstLoginsCreateOneAccount`, `Auth02StayLoggedInTest.concurrentRefreshSucceedsOnce`, `Auth03LinkAccountTest.concurrentLinkSucceedsOnce`
- 지원 코드(다음 기능도 함께 쓰고, 함께 잠긴다): `support/FakeProviders`(가짜가 실제 공급자처럼 답하는지), `support/AcceptanceTest`(`signUp`, 테스트 시계), `support/ApiAssertions`(`expectLoginRequired`, `expectHiddenFromOtherUser`), `support/Concurrently`
