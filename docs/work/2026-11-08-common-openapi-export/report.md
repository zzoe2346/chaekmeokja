# Report: 서버 OpenAPI 문서 내보내기

plan: [plan.md](plan.md) · Stack: #155~#158

Stopped: none
Reviewed: 2026-11-17

## Read first
- ship: 스크립트 의심 검사 2. FAIL 줄 그대로: `FAIL #156(openapi-file) 2 16667cf 판정 줄을 지우거나 고치거나 주석으로 감쌌다(server/src/test/java/com/chaekmeokja/common/openapi/OpenApiDocumentTest.java): @TestPropertySource(properties = "chaekmeokja-test.openapi.build=second")`. 근거: `ship_check.py`의 `JUDGMENT`에 `@Test`가 단어 경계 없이 있어 `@TestPropertySource`에도 맞는다. 지운 줄은 테스트 컨텍스트 설정(준비 줄)이고 단언·`@Test`·입력이 아니다(`docs/dev/testing.md` 판정 줄 표). 커밋 16667cf는 `준비 고침` 커밋이다. 고치려면 `JUDGMENT`의 `@Test`를 `@Test\b`로. 같은 실행의 다른 결과: 검사 0 FAIL(main에 #160이 더해짐, rebase로 고칠 수 있음), V 21/21 PASS, red NOTE만, CI 4층 모두 초록. → 오탐 고침 #171(`@Test\b`)이 main에 머지돼 Stopped를 none으로 되돌리고 스택을 main 위에 다시 쌓았다
- ship: 검사 1 FAIL — PR #156·#157 `server-test` 실패(run 42464077315, 42464079635). 원인은 `java.lang.OutOfMemoryError`(테스트 JVM 힙 512MB, 문서 테스트 컨텍스트 1개 더). 구현만 고쳐서는 줄일 수 없다(V21이 문서 없는 컨텍스트를 따로 요구). 힙을 올리는 `build.gradle.kts` 줄은 검사 3이 막아 고쳐 보지 않았다. PR #154(테스트 힙 1GB)를 사람이 "머지해"로 머지한 뒤 스택을 rebase하고 `/ship`을 다시 돌린다. → 사람이 채팅에서 "머지해"로 #154를 머지했다. Stopped를 none으로 되돌리고 스택을 main 위에 다시 쌓았다
- build: 전체 `./gradlew test`가 테스트 JVM 힙 512MB를 넘는다(문서 테스트 컨텍스트 1개). 힙 1GB 폴더 없는 PR #154를 열었다. 사람이 "머지해"로 머지해야 이 스택의 CI가 초록이 된다(`build.gradle.kts`는 `/ship` 검사 3이 막는다)
- 3: `@Nullable`은 대표 응답 5개 밖(`/me`, 로그인, 세션, 사진, 문장)도 코드를 읽고 붙였다. 실제 응답으로 확인한 것은 5개뿐이다
- slice: 다시 만드는 명령이 spec의 `-Dopenapi.write=true`가 아니라 `OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun`이다(`build.gradle.kts`에 의존성 밖 줄을 못 더함)
- design: springdoc은 testImplementation만, 운영에 문서 주소 없음. 로컬 프로필 켜기·Swagger UI는 버림 (spec Decisions, 위험: 노출, 묻지 않음)

## Assumptions
- 1: V20의 "springdoc과 swagger 이름의 jar"는 "문서 주소를 만드는 jar"(`org.springdoc:*`, `io.swagger.core.v3:swagger-core*`, `swagger-ui`)로 읽는다. main에서도 `anthropic-java`가 `swagger-annotations`·`jsonschema-module-swagger-2`를 끌어와 글자 그대로면 늘 실패한다. 주석·스키마 모듈은 문서 주소를 만들지 않는다 (위험: 데이터노출)
- 1: operationId는 `<컨트롤러 이름><메서드 이름>`(`actionList`). springdoc 기본값은 `list_1`처럼 번호가 붙어 컨트롤러를 더하면 iOS 생성 코드의 이름이 밀린다
- 1: 안쪽 record의 스키마 이름은 바깥 타입 이름을 붙인다(`MeResponseAgreements`). 기본값은 `MeResponse.Agreements`와 `AppConfigResponse.Agreements`를 한 스키마로 합쳐 앱 설정 응답 모양이 틀린다
- 1: 응답 media type은 `application/json`(`springdoc.default-produces-media-type`). 기본값은 `*/*`
- 1: 쿼리 `limit`은 문서에 `string`이다. 컨트롤러가 `String`으로 받아 직접 검사하므로 코드 그대로 둔다
- slice: 대표 응답 검증(V8~V15)은 spec의 `common/openapi/`가 아니라 `acceptance/commonopenapiexport/`에 둔다. 책·세션·문장·해보기를 만드는 도우미가 `acceptance/support`에 있고, testing.md "Acceptance tests"의 자리 규칙을 따른다. 문서 만들기·파일 검사(V1~V7, V16~V21)는 spec대로 `common/openapi/`
- slice: 테스트 안에서 문서는 springdoc 엔드포인트를 문서 테스트에서만 켜서 받는다(`OpenApiResource` 직접 호출보다 springdoc 버전에 덜 묶인다). `server/src/test/resources/`는 고칠 수 없어(`/ship` 검사 3) 기본값 `springdoc.api-docs.enabled: false`를 `src/main/resources/application.yml`에 둔다. 다른 테스트와 V21 운영 쪽은 문서 주소가 없다(404) (위험: 데이터노출)
- slice: 다시 만드는 명령은 spec의 `-Dopenapi.write=true` 대신 `OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun`. Gradle `-D`는 테스트 JVM에 가지 않고, 넘기려면 `build.gradle.kts`에 의존성이 아닌 줄이 필요한데 `/ship` 검사 3이 막는다. 환경 변수는 테스트 JVM까지 간다
- slice: V20은 테스트가 `./gradlew dependencies`를 하위 프로세스로 돌려 `runtimeClasspath`를 본다. JUnit은 운영 classpath를 볼 수 없고, Gradle 검사 작업은 `build.gradle.kts`에 못 둔다 (위험: 데이터노출)
- slice: `json-schema-validator`도 단위 1 구현 커밋에서 더한다. 서버 테스트 커밋은 아래 층 의존성으로 컴파일돼야 한다(`red_check.py`는 Java 컴파일 실패를 종료 2로 본다)
- slice: spec의 위험 이름 "노출"은 risk.md의 `데이터노출`로 읽는다
- 3: `@Nullable`을 붙인 칸은 코드에서 null을 넘기는 곳, nullable 칼럼, spec 예시로 찾았다(37칸). 판정이 애매한 칸은 이렇게 정했다. 칼럼은 nullable이지만 코드가 늘 채우는 `ActionView.savedAt`·`SessionItem.endedAt`·`bookTitle`들은 필수, 코드에 `? null :`이 있는 `HighlightItem.book`·`HighlightDetail.photoId`·`SimilarHighlight.bookId`는 null 가능, `MeResponse.Settings.reviewTime`·`timeZone`은 null 가능(리뷰 ②)
- 3: `$ref` 칸의 null은 `anyOf: [{$ref}, {type: "null"}]`로 적는다. 3.1에서 `$ref`와 `type`을 한 스키마에 같이 둘 수 없어서다
- 3: 요청과 응답에 함께 쓰이는 record는 응답 규칙(모두 필수)에서 뺀다. 지금은 그런 record가 없다

## Changes
- 1: V17 준비 고침. 두 번째 빌드(`SecondBuild`)가 설정 값 하나를 더해 컨텍스트를 하나 더 띄우던 것을 같은 컨텍스트로 바꿨다. 전체 실행에서 테스트 JVM 힙(512MB)이 넘쳐 `OutOfMemoryError`와 뒤 테스트의 DB 연결 거부가 났다(lessons.md 2026-11-07과 같음). 대신 `springdoc.cache.disabled: true`로 요청마다 문서를 처음부터 다시 만든다
- 1: springdoc 만들기 설정을 `src/main/resources/application.yml`의 `springdoc`에 뒀다(`server/src/test/resources/`는 `/ship` 검사 3이 막는다). 운영 classpath에 springdoc이 없어 효력은 테스트에만 있다
- 1: springdoc 기본 `ModelResolver` 대신 이름 규칙이 다른 것을 쓰면서 3.1 모드를 켜지 않아 객체 스키마의 `type: object`가 빠졌다. 단위 3에서 찾아 단위 1 커밋에서 `openapi31`을 켜고 스택을 다시 쌓았다(푸시 전)
- 2·3: 문서 고치기를 단위마다 새 파일(`OpenApiSecurityConfig`, `OpenApiNullabilityConfig`)로 뒀다. `/ship` 검사 2는 구현 커밋이 `server/src/test`의 있던 파일을 고치는 것을 막는다

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 계약: operationId에 `_N` 번호가 붙어 컨트롤러를 더하면 iOS 메서드 이름이 바뀐다(리뷰 ①) | Medium | fixed | `OperationCustomizer`로 `<컨트롤러><메서드>` | 1 |
| 계약: 응답 media type이 `*/*`(리뷰 ①) | Medium | fixed | `default-produces-media-type: application/json` | 1 |
| 계약: 안쪽 record 이름이 겹쳐 `AppConfigResponse.Agreements`가 `MeResponse.Agreements`로 덮인다(구현 중 찾음) | Medium | fixed | 스키마 이름에 바깥 타입 이름을 붙인다 | 1 |
| 계약: 쿼리 `limit`이 `string`(리뷰 ①) | Low | kept | 코드가 `String`으로 받는다. 문서는 코드 그대로 | 1 |
| 데이터노출: 이 층 파일에 `security`·`ErrorResponse`가 없다(리뷰 ②) | Medium | kept | 단위 2(V3·V4·V6·V7)가 채운다. 스택은 한꺼번에 머지된다 | 1 |
| 계약: 대표 응답 스키마 검증이 이 층에 없다(리뷰 ②) | Medium | kept | 단위 3(V9~V15)이 채운다 | 1 |
| V20 하위 프로세스 gradle이 바깥 실행과 겹치면 느리다(리뷰 ①②) | Low | kept | 5분 제한이 있고 CI는 한 번만 돈다 | 1 |
| 운영 쪽 V21이 401·404를 가리지 않는다(리뷰 ②) | Low | kept | 2xx가 아니면 문서 주소가 없다는 spec 그대로 | 1 |
| V6은 공개 엔드포인트 수만 비교한다(리뷰 ①②) | Low | kept | 어느 곳이 공개인지는 V3이 이름으로 본다. 문서와 서버가 같은 `@PublicApi`로 정한다 | 2 |
| 401·403 같은 구체 에러 응답이 없고 `default` 하나(리뷰 ①②) | Low | kept | 엔드포인트별 에러 코드 목록은 spec Deferred | 2 |
| `default` 응답을 덮어쓴다(리뷰 ②) | Low | kept | 지금 컨트롤러가 단 `default`가 없다. V7이 모두 `ErrorResponse`인지 본다 | 2 |
| 계약: `MeResponse.Settings.reviewTime`이 null로 나가는데 문서는 필수 string(리뷰 ②) | Medium | fixed | `reviewTime`·`timeZone`에 `@Nullable` | 3 |
| 계약: 대표 5개 밖 응답의 `@Nullable`은 실제 응답으로 확인하지 않는다(리뷰 ②) | Medium | kept | spec Decisions가 대표 5개만 검증하기로 했다(intent Q3). 코드를 읽어 붙였다 | 3 |
| 안쪽 record(`DraftView`, `SessionItem`)에 `@Nullable`이 없다(리뷰 ②) | Low | kept | 지금 null이 나오는 칸이 없다 | 3 |
| `Suggestion.result`(NON_NULL) 필수 빠짐을 보는 테스트가 없다(리뷰 ②) | Low | kept | 같은 규칙을 V15가 `pending`으로 본다 | 3 |
| `org.jspecify`를 직접 의존으로 두지 않았다(리뷰 ②) | Low | kept | Spring Framework 7이 api 의존으로 준다. spec Dependencies에 없다 | 3 |
| 요청·응답 겸용 record를 응답 규칙에서 뺀다(리뷰 ①) | Low | kept | 지금 그런 record가 없다. Assumptions에 적었다 | 3 |

## Not tested
- 1: 쿼리·경로 파라미터 타입과 `required`, `operationId`의 유일성·안정성은 테스트가 보지 않는다
- 1: `OPENAPI_WRITE=true`가 실제로 Gradle 테스트 JVM까지 가는지는 테스트가 보지 않는다(V19는 임시 파일로 흉내 낸다). 손으로 돌려 파일이 만들어지는 것은 봤다
- 1: V16 대조는 첫 줄만 바꾼 사본이다
- 1: `docs/common/openapi.yaml`은 Gradle 테스트 입력이 아니라, 이 파일만 고치면 로컬 `./gradlew test`가 UP-TO-DATE로 건너뛸 수 있다. CI는 처음부터 돈다
- 2: `GET /me`·`GET /library` 밖의 로그인 엔드포인트가 `bearerAuth`인지는 하나씩 보지 않는다(V6은 공개 수만)
- 2: 에러 본문 검증(V8)은 404 하나다. 400(`details`가 객체)·401 본문은 보지 않는다
- 3: V14는 구현 전에도 통과한다. springdoc이 `readingBookTotal`(long)을 `type: integer`로 적어 null을 이미 막는다. 단위 3의 규칙이 이 칸에 null을 더하지 않는지 지키는 회귀 검사다
- 3: `@Nullable`을 붙이지 않은 칸이 실제로 null이 되는지는 대표 응답 5개 밖에서 보지 않는다(`/me`, 로그인, 세션, 사진, 문장, 목록의 `nextCursor`)
- 3: `PendingItem.photoCount`가 값을 가진 줄, 제네릭 `CursorPage<T>`의 이름 맞춤은 테스트가 보지 않는다
