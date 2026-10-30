# 2. 인증 (AUTH-01~04)

docs/dev/api/auth.md 전체와 docs/dev/api/settings.md의 `GET /me`·`POST /me/agreements`, docs/product/features/auth.md의 AUTH-01~04와 P-AUTH-01·02를 구현해. 먼저 계획을 보여 줘.

## 범위

- `POST /auth/{provider}/login` (apple, kakao, google, naver), `POST /auth/link`, `POST /auth/refresh`, `POST /auth/logout`, `GET /me`, `POST /me/agreements`
- 테이블: `users`(email은 null 가능, 유일 제약 없음), `auth_providers`(`provider, provider_user_id` 유일), `refresh_tokens`, `user_agreements` (docs/dev/data-model.md 참고, Flyway 마이그레이션으로)
- 액세스 토큰 JWT 1시간, 리프레시 30일 + 쓸 때마다 교체. **폐기된 리프레시 토큰이 다시 오면 그 사용자의 토큰을 모두 끊는다**(재사용 탐지)
- 리프레시 토큰은 해시로만 저장

## 공급자 검증

- 공급자별 토큰 검증은 `ProviderTokenVerifier` 인터페이스로 감싸고, 이번 작업에서는 **테스트용 가짜 구현**과 애플(JWT 서명 검증 + `authorizationCode`를 애플 토큰 API로 교환해 리프레시 토큰을 암호화 저장, `docs/dev/api/auth.md`) 하나만 실제로 만든다. 카카오·구글·네이버는 인터페이스 구현 틀만.
- 실제 키나 시크릿은 저장소에 넣지 않는다(`.env.example`에 이름만).

## 테스트 (기능 ID를 이름에)

- AUTH-01 첫 로그인이면 계정 생성 + `isNewUser: true`, 두 번째는 같은 계정
- AUTH-02 refresh로 새 토큰, 쓴 토큰 재사용 시 401 + 모든 토큰 폐기
- AUTH-03 같은 이메일 다른 공급자 → 409 `ACCOUNT_EXISTS` + linkToken, link 후 공급자 2개. 이메일이 없으면 묻지 않고 새 계정
- AUTH-04 `ageConfirmed: true`가 아니면 422, 확인하면 `/me.agreements`에 버전·시각
- 보호된 엔드포인트에 토큰 없으면 401 `UNAUTHORIZED`

질문: JWT 라이브러리를 무엇으로 할지(jjwt vs nimbus) 먼저 장단점을 보여 주고 내가 고르게 해 줘.
