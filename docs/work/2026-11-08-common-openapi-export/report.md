# Report: 서버 OpenAPI 문서 내보내기

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- slice: 다시 만드는 명령이 spec의 `-Dopenapi.write=true`가 아니라 `OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun`이다(`build.gradle.kts`에 의존성 밖 줄을 못 더함)
- design: springdoc은 testImplementation만, 운영에 문서 주소 없음. 로컬 프로필 켜기·Swagger UI는 버림 (spec Decisions, 위험: 노출, 묻지 않음)

## Assumptions
- slice: 대표 응답 검증(V8~V15)은 spec의 `common/openapi/`가 아니라 `acceptance/commonopenapiexport/`에 둔다. 책·세션·문장·해보기를 만드는 도우미가 `acceptance/support`에 있고, testing.md "Acceptance tests"의 자리 규칙을 따른다. 문서 만들기·파일 검사(V1~V7, V16~V21)는 spec대로 `common/openapi/`
- slice: 테스트 안에서 문서는 springdoc 엔드포인트를 문서 테스트에서만 켜서 받는다(`OpenApiResource` 직접 호출보다 springdoc 버전에 덜 묶인다). `server/src/test/resources/`는 고칠 수 없어(`/ship` 검사 3) 기본값 `springdoc.api-docs.enabled: false`를 `src/main/resources/application.yml`에 둔다. 다른 테스트와 V21 운영 쪽은 문서 주소가 없다(404) (위험: 데이터노출)
- slice: 다시 만드는 명령은 spec의 `-Dopenapi.write=true` 대신 `OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun`. Gradle `-D`는 테스트 JVM에 가지 않고, 넘기려면 `build.gradle.kts`에 의존성이 아닌 줄이 필요한데 `/ship` 검사 3이 막는다. 환경 변수는 테스트 JVM까지 간다
- slice: V20은 테스트가 `./gradlew dependencies`를 하위 프로세스로 돌려 `runtimeClasspath`를 본다. JUnit은 운영 classpath를 볼 수 없고, Gradle 검사 작업은 `build.gradle.kts`에 못 둔다 (위험: 데이터노출)
- slice: `json-schema-validator`도 단위 1 구현 커밋에서 더한다. 서버 테스트 커밋은 아래 층 의존성으로 컴파일돼야 한다(`red_check.py`는 Java 컴파일 실패를 종료 2로 본다)
- slice: spec의 위험 이름 "노출"은 risk.md의 `데이터노출`로 읽는다

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
