---
paths:
  - "server/src/test/**"
---

# 서버 테스트를 다룰 때

공통 규칙은 `tests.md`. 여기는 서버에서만 필요한 것.

- 채점 파일(`ArchitectureRulesTest`, `ModularityTest`, `TestcontainersConfiguration`)을 고치면 `pr-check`가 block한다. 목록의 출처는 `scripts/pr_check.py`의 `SCORING_FILES`.
- 판정 줄: `assert…`, `expect…`, `isEqualTo`, `status()` 같은 단언, `@Test`, `@DisplayName`, 요청 입력(`.uri(`, `.body(`), 기대값 리터럴, `advance(…)`.
- 있던 테스트 파일에 판정을 끄는 줄(`catch (`, `return;`, `if (…) 값 =`, `@Disabled`, `@ExtendWith`, 공통 도우미와 같은 이름의 메서드)을 더하지 않는다.

## Acceptance tests

- 자리: `server/src/test/java/com/chaekmeokja/acceptance/<패키지>/`. 패키지는 기능 이름에서 `-`를 지운 것(`session-reading` → `sessionreading`). 같은 기능의 패키지가 이미 있으면 그것을 쓴다(`user-settings` → `settings`).
- HTTP 요청·응답과 DB로만 확인한다. `acceptance.support` 밖의 서버 클래스를 import하지 않는다.
- 바탕 클래스와 도우미는 `acceptance/support/`:
  - `AcceptanceTest`: 서버, 가입, 시계
  - `ApiAssertions.expectError`: 에러 단언
  - `Concurrently`, `UserTokenQueue`: 동시 요청
- API로 만들 수 없는 사전 상태가 필요하면 이 패키지에 도우미를 두고, 이유를 주석에 적는다.

## Concurrency

- 동시성 규칙(세션 1개, 제안 3개 등)은 스레드를 여러 개 띄운 테스트로 확인한다(`Concurrently`).
- 요청이 모두 잠금 앞에 선 뒤 놓이게 해야 순서에 따라 흔들리지 않는다(`UserTokenQueue`).
- **버그가 날 수 있는 조합을 고른다.** 예를 들어 같은 책끼리처럼 같은 행을 두 경로가 잠그는 조합이어야 한다. 그다음 옛 코드에서 실패하는지 확인한다.

## Mocks and test levels

- 목(`@MockitoBean`, Boot 4)은 바깥 경계(애플 로그인, 객체 저장소, LLM)에만 쓴다. 우리 서비스·리포지토리, 다른 모듈의 공개 인터페이스를 목으로 바꾸지 않는다. 바꾸면 테스트가 구현을 따라 하게 된다.
- 테스트 수준:
  - 단위 테스트: 도메인 규칙, 서비스 분기
  - 통합 테스트: Testcontainers의 실제 PostgreSQL(H2를 쓰지 않는다)
- 모듈 하나의 테스트는 가능하면 `@ApplicationModuleTest`로 그 모듈만 띄운다.

## Machine checks

`./gradlew test`에서 함께 돈다.

- `ArchitectureRulesTest`가 인수 테스트에 대해 막는 것:
  - support 밖 import
  - 건너뛰기(`@Disabled`·조건부 실행·assume)
  - `@DisplayName` 없음, 단언 없음
  - 최상위·`@Nested`가 아닌 안쪽 클래스의 테스트(JUnit이 돌리지 않는다)
  - `@ExtendWith`·`@RegisterExtension`·`@MockitoBean`·`@TestConfiguration`·`@Primary`(support 밖)
  - `AcceptanceTest`를 상속하지 않은 테스트 클래스
- `ModularityTest`: 모듈 경계(Spring Modulith)
- `junit-platform.properties`: JUnit이 찾았지만 돌리지 못하는 테스트(발견 경고)를 실패로 친다
- `AcceptanceTest`의 진입 메서드(`api`, `signUp`, `refreshed`, `login`, `clock` 등)는 `final`이라 테스트가 덮어쓸 수 없다

## Known pitfalls

자세한 것은 `acceptance/support/` 클래스 주석에 있다.

- **시계와 토큰**: `TestClock`이 서버 시계이고 JWT 만료도 이 시계로 본다. 시계를 액세스 토큰 수명(1시간)보다 많이 움직이면 401이 나니, `refreshed(user)`로 갱신한 사용자로 부른다.
- **리프레시 토큰은 회전한다**: 한 번 쓴 리프레시 토큰은 다시 쓸 수 없다. `refreshed`가 돌려준 사용자를 이어 쓴다.
- **DB는 같이 쓴다**: 테스트끼리 지우지 않는다. 테스트마다 새 사용자(`signUp()`)로 겹치지 않게 한다.
  - 전체 표의 행 수("작업 0개")를 전제로 두지 않는다. 다른 테스트가 넣은 행이 섞인다. 자기 사용자·자기 세션의 행만 센다.
  - 같은 사용자가 세션을 또 열면 같은 제목의 책은 409 `BOOK_DUPLICATE`, 열린 세션이 있으면 409다. 다른 제목의 책으로 열고, 앞 세션을 닫은 뒤 시작한다.
- **동시 요청 순서**: 위 Concurrency.
- **컨텍스트는 설정마다 하나씩 캐시된다.** 가짜 빈이나 프로퍼티가 다른 테스트 바탕은 Spring 컨텍스트를 하나 더 띄우고, 테스트가 끝나도 들고 있다. 전체 실행에서만 드러난다.
  - 새 바탕을 만들기 전에 있는 바탕(`AcceptanceTest`, `ReminderSharedSettings` 등)을 쓴다. 비슷한 바탕이 여럿이면 설정을 한 클래스에 모아 컨텍스트 하나로 줄인다.
  - 캐시된 컨텍스트는 테스트 JVM 힙(`build.gradle.kts`의 `maxHeapSize`, 1GB)을 함께 쓴다. 넘치면 `OutOfMemoryError` 뒤로 다른 테스트가 DB 연결 거부로 줄줄이 실패한다.
  - 새 바탕을 만들면 `spring.datasource.hikari.maximum-pool-size`를 작게(1~4) 둔다. 컨텍스트마다 잡은 연결 풀의 합이 테스트 DB의 연결 상한(100)을 넘으면 뒤 테스트가 연결을 못 얻는다. 쉬는 연결(`minimum-idle`)도 0으로 둔다. 머지된 테스트에 `@TestPropertySource`를 더할 때도 같다.
  - `@DirtiesContext`를 쓰지 않는다. 닫힌 컨텍스트가 static 컨테이너를 돌려주는 `@Bean`(`TestcontainersConfiguration`)까지 내려, 뒤의 모든 테스트가 DB 연결 거부로 실패한다. 예약 작업을 멈춰야 하면 컨텍스트는 두고 그 작업만 멈춘다.
  - 하위 바탕의 `@DynamicPropertySource`는 부모(`AcceptanceTest`)가 준 같은 키를 덮지 못한다. 덮어야 하면 `OverridingProperties`를 쓴다.
  - 다른 모듈에 같은 단순 이름의 `@Component`가 있으면 빈 이름이 겹쳐 컨텍스트가 뜨지 않는다. 모듈 이름을 붙인 클래스 이름을 쓴다.
- **바깥 HTTP의 재시도**: 클래스패스의 Apache HttpClient(AWS SDK가 끌어옴)는 503에 POST를 1초 뒤 다시 보낸다. 첫 응답을 봐야 하면 `NoRetryApi`로 보낸다.
- **presigned URL은 실제 시각으로 서명된다**: `TestClock`으로 바꿀 수 없고, 같은 초에 다시 서명하면 주소가 같다.
