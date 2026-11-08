# Spec: 서버 OpenAPI 문서 내보내기

intent: [intent.md](intent.md) · previous: none
depends: none
roadmap: none
linear: SEO-15

## Design

API 동작과 요청·응답 모양은 바꾸지 않는다. 바뀌는 것은 문서 파일, 테스트, 응답 record의 주석(annotation)뿐이다.

### 만드는 것

| 무엇 | 어디 | 설명 |
| --- | --- | --- |
| OpenAPI 파일 | `docs/common/openapi.yaml` | OpenAPI 3.1, YAML. 서버 코드에서 만든다. 손으로 고치지 않는다 |
| 문서 만들기 설정 | `server/src/test/java/com/chaekmeokja/common/openapi/` | 테스트에서만 쓰는 springdoc 설정과 고치기(customizer) |
| 검사 테스트 | 같은 폴더 | 파일 최신 검사, 엔드포인트 목록 검사, 대표 응답 스키마 검사 |
| 다시 만드는 명령 | `server/CLAUDE.md` 명령 절 | `./gradlew test --tests '*OpenApiExportTest' -Dopenapi.write=true` 꼴. 이름은 `/slice`가 정한다 |

### 문서의 모양

- `info.version`은 고정 문자열 `v1`. `servers`는 `https://api.chaekmeokja.app/v1` 하나(conventions "기본 주소"). 테스트가 띄운 임의 포트를 쓰지 않는다.
- 경로는 `/v1`을 뺀 꼴(`/books/{bookId}`)로 적는다. 앞의 `servers`가 `/v1`을 갖는다.
- 넣지 않는 것: `/error`(`ApiErrorController`), `/actuator/**`.
- 인증: `components.securitySchemes.bearerAuth`(HTTP Bearer, JWT). `@PublicApi`가 붙은 메서드는 `security: []`, 나머지는 `bearerAuth`.
- 공통 에러: `components.schemas.ErrorResponse` 하나(`code` string 필수, `message` string 필수, `details` object, null 가능). 모든 엔드포인트에 `default` 응답으로 `ErrorResponse`를 단다.
- 필수와 null:
  - 응답 record의 모든 칸은 `required`다.
  - `null`이 될 수 있는 칸은 `org.jspecify.annotations.Nullable`을 붙이고, 문서에서 `type: [<타입>, "null"]`이 된다.
  - `@JsonInclude(NON_NULL)`이 붙은 칸은 `required`에서 뺀다(값이 없으면 키가 없다).
- 순서: 경로, 스키마, 속성을 이름순으로 쓴다. 같은 코드면 같은 바이트가 나온다.

### 흐름

```
./gradlew test
  └ OpenApiExportTest: 앱을 띄워 springdoc이 만든 문서(YAML)를 받는다
       ├ docs/common/openapi.yaml과 바이트 비교 → 다르면 실패(다시 만드는 명령을 메시지에)
       └ -Dopenapi.write=true면 파일을 덮어쓴다
  └ OpenApiResponseSchemaTest: 대표 응답을 실제로 받아 문서 스키마로 검증
```

## Decisions

- 파일로 내보내고 저장소에 커밋한다. iOS는 서버를 띄우지 않고 이 파일을 쓴다 (intent Q1)
- springdoc은 테스트에서만 쓴다(`testImplementation`). 운영 서버에는 문서 주소가 없고 `SecurityConfig`는 바꾸지 않는다. 버린 것: 로컬 프로필에서만 `/v3/api-docs` 켜기(설정 실수로 운영에 노출될 수 있음), 운영에서 Swagger UI(API 구조가 밖에 드러남) (위험: 노출)
- 테스트 안에서 문서를 받는 방법: springdoc 엔드포인트를 테스트 설정에서만 열거나 `OpenApiResource`를 직접 부른다. `/slice`가 고른다. 어느 쪽이든 `src/main`의 보안 설정은 건드리지 않는다
- 파일 위치는 `docs/common/openapi.yaml`. 서버와 iOS가 함께 쓰는 계약이라 `server/`나 `ios/` 안에 두지 않는다(루트 `CLAUDE.md` "세 부분은 아래 길로만 이어진다"). iOS 패키지가 이 파일을 어떻게 가져갈지(링크, 복사)는 iOS 생성 폴더가 정한다
- YAML로 쓴다. PR diff에서 읽기 쉽다. `swift-openapi-generator`는 YAML과 JSON을 모두 받는다
- OpenAPI 3.1로 쓴다. null을 `type`에 넣는 꼴이 JSON Schema와 같아 응답 검증기에 그대로 쓸 수 있다. `swift-openapi-generator`는 3.0과 3.1을 받는다
- 필수와 null은 응답 record에서 읽는다. 모든 칸이 필수, `@Nullable`만 null 가능, `@JsonInclude(NON_NULL)`은 필수 아님. 지금 코드에는 `@Nullable`이 없으므로 실제로 null이 되는 칸에 붙인다. 붙일 칸은 각 기능 spec의 응답 예시와 코드에서 찾는다(예: 해보기 출처의 `highlightId`·`text`). 동작은 바뀌지 않는다
- 요청 본문도 같은 규칙. `@NotNull`·`@NotBlank`가 붙은 칸만 필수다(요청은 보내지 않아도 되는 칸이 많다. `PATCH`는 보낸 칸만 바꾼다)
- 응답 스키마 검증은 대표 응답 5개만 한다(서재, 책 상세, 되짚어 보기, 해보기 상세, 지운 문장이 출처인 해보기). 모든 엔드포인트를 검증하지 않는다 (intent Q3)
- 엔드포인트 목록은 Spring의 핸들러 매핑과 문서 경로를 맞대 본다. 컨트롤러를 더하고 파일을 안 만들면 V1이 잡는다
- 엔드포인트마다 나올 수 있는 에러 코드 목록은 넣지 않는다. `default` 응답 하나로 둔다 (intent Q2)
- 새 기능 ID 영역 `API`(서버 API 계약 문서)를 `docs/work/README.md` "기능 ID 읽는 법"에 더한다
- `docs/open-questions.md` "iOS 프로젝트" 줄의 "API 클라이언트를 손으로 쓸지 OpenAPI에서 생성할지"는 `2026-11-08-ios-foundation`이 지운다. 이 폴더는 고치지 않는다
- Dependencies: `org.springdoc:springdoc-openapi-starter-webmvc-api:3.2.0` testImplementation (문서 만들기. 3.2.0은 Spring Boot 4.1.2를 부모로 빌드되어 이 서버와 버전이 같다. UI 없는 `-api`만 쓴다. 비교: 손으로 YAML 쓰기는 코드와 어긋난다), `com.networknt:json-schema-validator:3.0.9` testImplementation (대표 응답을 문서 스키마로 검증. JSON Schema 2020-12를 지원해 OpenAPI 3.1 스키마를 그대로 쓴다. 비교: `swagger-request-validator`는 Spring 7·Jakarta 지원을 확인하지 못했다)

<!-- 읽음: docs/common/conventions.md "공통 규칙"·"엔드포인트 한눈에 보기" (문서가 맞출 규칙)
     읽음: server/build.gradle.kts, server/CLAUDE.md 명령·패키지 구조 (의존성, 명령 위치)
     읽음: SecurityConfig.java (@PublicApi로 공개 여부를 정함), ApiPathConfig.java (/v1을 붙이는 곳), ApiErrorController.java
     읽음: work/2026-11-08-ios-foundation/docs 브랜치 spec Decisions "API 클라이언트" (iOS가 기대하는 것)
     읽음: docs/dev/testing.md iOS 절, docs/open-questions.md "개발", docs/dev/decisions 목록 (OpenAPI ADR 없음)
     읽음: Maven Central springdoc-openapi 3.2.0 pom (parent spring-boot-starter-parent 4.1.2) -->

## Verify

- V1 (API-01) 문서의 (메서드, 경로) 집합 = 서버 핸들러 매핑의 (메서드, 경로) 집합에서 `/error`·`/actuator/**`를 뺀 것 → 같다 / 대조: 핸들러 매핑에서 하나를 뺀 집합과 비교 → 검사가 그 경로를 이름으로 대며 실패한다
- V2 (API-01) 문서의 엔드포인트마다 요청 본문이 있는 메서드(`POST`·`PUT`·`PATCH` 중 본문을 받는 것)는 `requestBody` 스키마가, 모든 엔드포인트는 2xx 응답이 있다 → 빠진 엔드포인트 0개
- V3 (API-01) `POST /auth/{provider}/login`, `POST /auth/refresh`, `GET /app-config`의 `security` → `[]` / 대조: `GET /me`, `GET /library` → `bearerAuth`
- V4 (API-01) `components.securitySchemes.bearerAuth` → `type: http`, `scheme: bearer`, `bearerFormat: JWT`. V3의 `GET /me`가 가리키는 이름이 이것이다
- V5 (API-01) 요청 본문 `required`: `POST /auth/{provider}/login` → `[token]`(`@NotBlank`만), `POST /auth/refresh` → `[refreshToken]` / 대조: `PATCH /actions/{actionId}`(검증 주석 없음) → `required` 없음
- V6 (API-01) `@PublicApi`가 붙은 메서드 수 = 문서에서 `security: []`인 엔드포인트 수
- V7 (API-02) `components.schemas.ErrorResponse` → `code`·`message`가 필수 string, `details`는 null 가능. 모든 엔드포인트의 `default` 응답 → `ErrorResponse`를 가리킨다
- V8 (API-02) 실제 `GET /books/{없는 ID}` 응답(404) → `ErrorResponse` 스키마 검증 통과 / 대조: `code`를 지운 같은 본문 → 검증 실패
- V9 (API-03) 책 1권, 열린 세션 없음, 오늘의 복습 없음일 때 실제 `GET /library` 응답 → `/library` 200 스키마 검증 통과 / 대조: 같은 응답에서 필수 칸 하나(`readingBookTotal`)를 지운 본문 → 검증 실패
- V10 (API-03) 세션 2개, 문장 3개인 책의 실제 `GET /books/{bookId}` 응답 → 스키마 검증 통과 / 대조: 같은 응답에서 `sessions`를 지운 본문 → 검증 실패
- V11 (API-03) 표시한 문장과 추천 문장이 있는 사진 1장인 세션의 실제 `GET /sessions/{sessionId}/review` 응답 → 스키마 검증 통과 / 대조: 같은 응답에서 맨 위 필수 칸 하나를 지운 본문 → 검증 실패
- V12 (API-03) 출처 문장이 있는 해보기의 실제 `GET /actions/{actionId}` 응답 → 스키마 검증 통과 / 대조: 같은 응답에서 `sources`를 지운 본문 → 검증 실패
- V13 (API-03) 출처 문장을 지운 해보기의 실제 `GET /actions/{actionId}` 응답(출처의 `highlightId`·`text`가 `null`, `deleted: true`) → 스키마 검증 통과 / 대조: 문서에서 그 칸의 null 허용을 뺀 스키마로 검증 → 실패
- V14 (API-03) null이 될 수 없는 칸에 `null`을 넣은 본문(`GET /library`의 `readingBookTotal: null`) → 검증 실패
- V15 (API-03) `@JsonInclude(NON_NULL)`인 서재 `pending` 줄 스키마 → `suggestionCount`·`photoCount`는 `required`에 없고 `type`·`sessionId`는 있다. 되짚어 보기 줄만 있는 실제 `GET /library` 응답(`suggestionCount` 키 없음) → 검증 통과 / 대조: `suggestionCount`를 `required`에 넣은 스키마로 검증 → 실패
- V16 (API-04) 서버가 만든 문서와 `docs/common/openapi.yaml` → 바이트가 같다 / 대조: 파일의 한 줄을 바꾼 사본과 비교 → 실패하고, 메시지에 다시 만드는 명령이 있다
- V17 (API-04) 같은 코드로 문서를 두 번 만든다 → 두 번의 바이트가 같다
- V18 (API-04) 문서의 `servers` → 정확히 `[{url: https://api.chaekmeokja.app/v1}]`, `info.version` → `v1`. `/v1`·`/error`·`/actuator`로 시작하는 경로 0개. 경로, 스키마, 속성 키가 이름순이다
- V19 (API-04) `-Dopenapi.write=true`로 돌리면 `docs/common/openapi.yaml`이 서버 문서와 바이트가 같게 덮어써진다 / 대조: 플래그 없이 돌리면 파일이 바뀌지 않는다(실패만 한다). `server/CLAUDE.md`에 그 명령 문자열이 있고 V16 실패 메시지의 명령과 같다
- V20 (API-04, 위험: 노출) Gradle `runtimeClasspath`(운영 jar에 들어가는 것) → `springdoc`과 `swagger` 이름의 jar가 없다 / 대조: `testRuntimeClasspath` → `springdoc-openapi-starter-webmvc-api`가 있다
- V21 (API-04, 위험: 노출) 운영과 같은 설정(테스트용 문서 설정 없이)으로 띄운 앱에 `GET /v3/api-docs` → 2xx가 아니다(401 또는 404) / 대조: 테스트용 문서 설정을 켠 앱 → 200(경로 오타로 막힌 것이 아님)

## Deferred

- 엔드포인트마다 나올 수 있는 에러 코드 목록(intent Q2)
- iOS 패키지가 `docs/common/openapi.yaml`을 가져가는 방법과 생성 패키지 붙이기: 다음 iOS 폴더
- CI에서 iOS 쪽이 이 파일 변경을 감지해 iOS 테스트를 돌릴지: iOS 생성 폴더
