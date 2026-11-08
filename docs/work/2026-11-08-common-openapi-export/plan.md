# Plan: 서버 OpenAPI 문서 내보내기

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- 서버에 OpenAPI 도구가 없다. 컨트롤러 15개(`ApiErrorController` 빼고), `/v1`은 `ApiPathConfig`가 `com.chaekmeokja` 컨트롤러에만 붙인다. 공개는 `@PublicApi` + `SecurityConfig`.
- `@JsonInclude(NON_NULL)`은 `LibraryResponse`, `SuggestionsView` 두 곳. `@Nullable`은 없다.
- 열린 PR 없음. 먼저 머지할 PR 없음.

## Shape
- 의존성(testImplementation만, 둘 다 단위 1 구현 커밋에): `springdoc-openapi-starter-webmvc-api:3.2.0`, `json-schema-validator:3.0.9`. 단위 2·3의 테스트 커밋이 검증기를 import해도 컴파일되게 단위 1에서 미리 더한다.
- `/ship` 검사 3 때문에 `build.gradle.kts`에는 의존성 줄만, `server/src/test/resources/`는 고치지 않는다.
- `src/main/resources/application.yml`: `springdoc.api-docs.enabled: false`(운영과 다른 테스트의 기본. 운영 classpath에는 springdoc이 없다).
- `src/test/.../common/openapi/`: 문서 테스트는 `@SpringBootTest(properties = "springdoc.api-docs.enabled=true")`로 띄우고, 로그인한 토큰으로 `GET /v3/api-docs`(JSON, 구조 검사)와 `GET /v3/api-docs.yaml`(파일 비교)을 받는다. 고치기(`OpenApiCustomizer`: `/v1` 떼기, `servers`, `info.version`, `bearerAuth`, `security`, `ErrorResponse`·`default`, required·null 규칙, 이름순)는 같은 패키지의 새 `@Configuration`(springdoc이 켜졌을 때만)으로, 구현 커밋에 둔다.
- 파일 쓰기: `OpenApiExportTest`가 환경 변수 `OPENAPI_WRITE=true`일 때 덮어쓴다(Gradle `-D`는 테스트 JVM에 가지 않고 `build.gradle.kts`를 고칠 수 없다).
- V20: 테스트가 `./gradlew dependencies --configuration runtimeClasspath`(와 `testRuntimeClasspath`)를 하위 프로세스로 돌려 본다.
- 대표 응답 검증: `acceptance/commonopenapiexport/`(`AcceptanceTest` 도우미로 데이터를 만든다). 스키마는 `docs/common/openapi.yaml`에서 읽는다.
- `src/main`: 실제로 null이 되는 응답 record 칸에 `org.jspecify.annotations.Nullable`만 더한다. 동작은 바뀌지 않는다.
- 다시 만드는 명령: `OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun`.

## Verify
- 전체: `cd server && ./gradlew test`
- 단위 1: `./gradlew test --tests '*OpenApiExportTest' --tests '*OpenApiExposureTest'`
- 단위 2: `./gradlew test --tests '*.common.openapi.*' --tests '*.commonopenapiexport.*ErrorResponse*'`
- 단위 3: `./gradlew test --tests '*.commonopenapiexport.*'`

## Units

### 1. 저장소에 서버 코드로 만든 OpenAPI 파일이 있고, 코드와 어긋나면 테스트가 실패한다
- Branch: openapi-file
- Depends on: none
- Done when: API-01(엔드포인트 목록·요청·응답), API-04
- Tests: V1, V2, V5, V16, V17, V18, V19, V20, V21
- Touches: server 빌드 설정(의존성), `application.yml`, `common` 테스트(openapi), `docs/common/openapi.yaml`, `server/CLAUDE.md` 명령 절, `docs/work/README.md` 기능 ID
- Risk: 데이터노출(spec의 "노출": 운영에 문서 주소가 생기지 않는가)
- Size: M

### 2. 문서에 인증 방식과 공통 에러 응답이 있다
- Branch: openapi-security-errors
- Depends on: 1
- Done when: API-01(인증 방식), API-02
- Tests: V3, V4, V6, V7, V8
- Touches: `common` 테스트(openapi 고치기), `acceptance/commonopenapiexport`, `docs/common/openapi.yaml`
- Risk: none
- Size: S

### 3. 필수 칸과 null이 될 수 있는 칸을 문서가 맞게 말하고, 대표 응답이 그 스키마에 맞는다
- Branch: openapi-nullability
- Depends on: 2
- Done when: API-03
- Tests: V9, V10, V11, V12, V13, V14, V15
- Touches: 여러 모듈의 `api` 응답 record(주석만), `common` 테스트(openapi 고치기), `acceptance/commonopenapiexport`, `docs/common/openapi.yaml`
- Risk: 계약(응답 모양은 그대로, 문서의 필수·null만 정한다)
- Size: M

## App-only
none

## Rejected
- 운영·로컬 프로필에서 `/v3/api-docs` 켜기: spec Decisions(노출).
- 단위를 문서 만들기 하나로 묶기: 대표 응답 검증까지 넣으면 L이고, 필수·null 규칙은 따로 리뷰하는 편이 낫다.
- V5를 단위 3에: springdoc 기본값이 이미 `@NotBlank`로 `required`를 만든다. 처음 나오는 단위 1에 두고, 단위 3의 "응답은 모두 필수" 규칙이 요청에 번지지 않는지 지키게 한다.

## Deferred
- spec Deferred 그대로(에러 코드 목록, iOS가 파일을 가져가는 방법, iOS CI 감지).
