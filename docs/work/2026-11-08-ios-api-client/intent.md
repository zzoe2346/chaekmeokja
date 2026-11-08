# Intent: iOS API 클라이언트 생성과 인증

## Problem

- `ios/Packages/APIClient`는 비어 있다(이름 상수뿐). 화면(SEO-27)이 서버를 부를 길이 없다.
- 요청·응답 모양을 손으로 옮기면 서버가 바뀌어도 앱을 실행해 봐야 어긋남을 안다. ADR 0030은 서버 OpenAPI에서 만들기로 정했고, 서버는 `docs/common/openapi.yaml`을 내보낸다(`2026-11-08-common-openapi-export`).
- 액세스 토큰은 1시간이면 만료된다. 화면마다 갱신을 다루면 동시 갱신으로 리프레시 토큰을 두 번 써서 모든 기기에서 로그아웃될 수 있다(AUTH-02 탈취 감지).

## Outcome

- `APIClient` 패키지가 `openapi.yaml`로 만든 클라이언트를 갖고, 화면 모델은 프로토콜로 받아 쓴다(ADR 0029, 0030).
- 인증 헤더, 토큰 갱신, 공통 에러는 이 패키지가 한 곳에서 다룬다. 화면은 신경 쓰지 않는다.
- 서버 계약과 앱이 어긋나면 앱을 실행하기 전에 빌드나 테스트가 실패한다.

## Done when

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| IOS-11 | 앱 개발자는 서버 계약대로 만든 호출을 쓴다 | `APIClient`가 `docs/common/openapi.yaml`로 빌드 때 클라이언트를 만든다. 생성 코드는 커밋하지 않는다. 파일과 패키지가 보는 문서가 다르면 테스트가 실패한다 |
| IOS-12 | 사용자는 로그인하면 내 데이터를 본다 | 인증이 필요한 호출에는 `Authorization: Bearer <액세스 토큰>`이 붙고, 로그인·갱신·`/app-config`에는 붙지 않는다 |
| IOS-13 | 사용자는 토큰이 만료돼도 모르고 계속 쓴다 | `401 UNAUTHORIZED`면 `/auth/refresh`로 갱신한 뒤 같은 요청을 한 번만 다시 보낸다. 여러 요청이 동시에 401을 받아도 갱신은 한 번만 부른다 |
| IOS-14 | 사용자는 갱신이 안 될 때만 로그인 화면을 본다 | 갱신이 `401 REFRESH_TOKEN_INVALID`면 저장한 토큰을 지우고 "로그아웃됨"을 한 번 알린다. 다시 보낸 요청이 또 401이어도 더 갱신하지 않는다 |
| IOS-15 | 사용자는 실패하면 서버가 준 안내를 본다 | 서버 `ErrorResponse`는 `code`·`message`를 가진 앱 에러로, 연결 실패는 따로 구분된 에러로 바뀐다. 화면은 `code`로 나눈다 |
| IOS-16 | 사용자는 로그인하고 로그아웃한다 | Apple 토큰으로 `POST /auth/apple/login`(`/auth/{provider}/login`)을 부르면 받은 토큰을 기기에 저장한다. 로그아웃은 `POST /auth/logout`을 부르고 저장한 토큰을 지운다. 앱을 다시 켜도 저장한 토큰을 쓴다 |

## Out of scope

- 기능별 호출 묶음과 앱 모델(서재, 되짚어 보기 등): 그 화면 폴더(SEO-27)
- `GET /app-config` 캐시와 최소 버전 검사(S19): S19 화면 폴더
- Apple 로그인 창(AuthenticationServices): S01 화면 폴더
- 기기 등록(`PUT /me/devices`), 푸시
- 객체 저장소 업로드(presigned URL), `Idempotency-Key` 보관: 촬영 화면 폴더. 클라이언트는 호출하는 쪽이 준 키를 헤더로 보내기만 한다
