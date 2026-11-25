# 테스트

테스트를 쓰고, 고치고, 검사하는 규칙을 모은 곳이다. 서버 명령과 Boot 4 주의는 [`server/CLAUDE.md`](../../server/CLAUDE.md), 위험한 곳의 기준은 [`risk.md`](risk.md)에 있다.

## Verify is the test

- 이슈의 Done when이 곧 테스트다. `/work`의 test-writer가 Done when을 테스트로 옮기고, `pr-check`는 PR 본문 Verification 표의 테스트가 이 PR이 만든 것이고 CI에서 통과했는지 본다(`docs/dev/git.md` "머지").
- 테스트 이름(`@DisplayName`·`@Test("…")`·`@pytest.mark.display`)은 `"<상황> → <기대>"`. 예: `@DisplayName("이미 열린 세션이 있으면 → 409 SESSION_ALREADY_OPEN")`
- 있던 테스트의 기능 ID·V 번호(`SES-01 V7 …`)는 그대로 둔다. 이름은 판정 줄이라 바꾸면 block이다.
- `pr-check`는 Verification 표의 이름을 더한 줄의 테스트 이름과 맞춘다(`scripts/test_names.py`). 이스케이프(`\"`)나 문자열 이어 붙이기를 써도 된다.

## Acceptance tests

- 자리: `server/src/test/java/com/chaekmeokja/acceptance/<패키지>/`. 패키지는 기능 이름에서 `-`를 지운 것(`session-reading` → `sessionreading`). 같은 기능의 패키지가 이미 있으면 그것을 쓴다(`user-settings` → `settings`).
- HTTP 요청·응답과 DB로만 확인한다. `acceptance.support` 밖의 서버 클래스를 import하지 않는다.
- 바탕 클래스와 도우미는 `acceptance/support/`:
  - `AcceptanceTest`: 서버, 가입, 시계
  - `ApiAssertions.expectError`: 에러 단언
  - `Concurrently`, `UserTokenQueue`: 동시 요청
- API로 만들 수 없는 사전 상태가 필요하면 이 패키지에 도우미를 두고, 이유를 주석에 적는다.

## Expectations and controls

- **먼저 실패를 본다.** 구현 없이 통과하는 테스트는 아무것도 확인하지 않으니 고친다.
- **기대값은 이슈 Done when의 고정값이다.** 코드를 돌려 얻은 값이나 코드와 같은 계산으로 만든 값을 쓰지 않는다.
- **두 질문을 떠올린다.**
  - 코드를 틀리게 바꾸면(409를 200으로, 한 번 저장을 두 번으로) 실패하나?
  - 결과는 그대로 두고 내부만 바꾸면 통과하나?
  - 둘 중 하나라도 아니면 고친다.
- **위험 테스트는 대조군과 짝으로 쓴다.** 막히는 경우만 보면 엉뚱한 이유로 통과할 수 있다(책이 아예 없어서 404). 같은 테스트에서 되는 경우도 본다.
  - 주인은 200 / 남은 404
  - 동시 두 번이면 201 하나와 409 하나, 행 1개
  - `limit=50`은 50개 / `limit=51`은 422

## Concurrency

- 동시성 규칙(세션 1개, 제안 3개 등)은 스레드를 여러 개 띄운 테스트로 확인한다(`Concurrently`).
- 요청이 모두 잠금 앞에 선 뒤 놓이게 해야 순서에 따라 흔들리지 않는다(`UserTokenQueue`).
- **버그가 날 수 있는 조합을 고른다.** 예를 들어 같은 책끼리처럼 같은 행을 두 경로가 잠그는 조합이어야 한다. 그다음 옛 코드에서 실패하는지 확인한다.

## Mocks and test levels

- 목(`@MockitoBean`)은 바깥 경계(애플 로그인, 객체 저장소, LLM)에만 쓴다. 우리 서비스·리포지토리, 다른 모듈의 공개 인터페이스를 목으로 바꾸지 않는다. 바꾸면 테스트가 구현을 따라 하게 된다.
- 테스트 수준:
  - 단위 테스트: 도메인 규칙, 서비스 분기
  - 통합 테스트: Testcontainers의 실제 PostgreSQL(H2를 쓰지 않는다)

## Changing tests after the test commit

`/work`에서 첫 `test:` 커밋이 채점 기준이다. 그 커밋은 테스트 폴더만 바꾼다. 그 뒤에는 이렇게 한다.

| 커밋 | 테스트 파일 |
| --- | --- |
| 구현(`feat(`, `fix(` 등) | 있던 테스트 파일은 건드리지 않는다. 새 테스트 파일만 된다 |
| 테스트 더하기(`test(`) | 더하기만. 있던 판정 줄을 지우거나 고치거나 주석으로 감싸지 않는다 |
| 준비 고침(`test(…): … 준비 고침`) | 준비 줄만 바꾼다. 판정 줄은 그대로 |

| 줄 | 무엇 |
| --- | --- |
| **판정 줄** | 단언(`assert…`, `expect…`, `isEqualTo`, `status()` 등), `@Test`, `@DisplayName`, 요청 입력(`.uri(`, `.body(`), 기대값 리터럴, **시계 이동 값**(`advance(…)`: 시간 시나리오에서는 시계가 입력이다) |
| **준비 줄** | 로그인, 토큰 갱신, 데이터 넣기, 도우미 호출, 주석 |

- 어느 커밋이든 있던 테스트 파일에 판정을 끄는 줄(`catch (`, `return;`, `if (…) 값 =`, `@Disabled`, `@ExtendWith`, 공통 도우미와 같은 이름의 메서드)을 더하지 않는다.
- 머지된 테스트의 판정 줄도 지우거나 고치지 않는다(고치면 block).
- 절차는 `/work` "준비 고치기", 검사는 `pr-check`의 test-weakening(block)이 한다. 판정 줄 모양의 정규식은 `scripts/pr_check.py`의 `JUDGMENT`다.
- 기대값이 틀려 보이면 고치지 않는다. PR 본문에 적고 사람이 정한다.

## Machine checks

`./gradlew test`에서 함께 돈다.

- `ArchitectureRulesTest`가 인수 테스트에 대해 막는 것:
  - support 밖 import
  - 건너뛰기(`@Disabled`·조건부 실행·assume)
  - `@DisplayName` 없음, 단언 없음
  - 최상위·`@Nested`가 아닌 안쪽 클래스의 테스트(JUnit이 돌리지 않는다)
  - `@ExtendWith`·`@RegisterExtension`·`@MockitoBean`·`@TestConfiguration`·`@Primary`(support 밖)
  - `AcceptanceTest`를 상속하지 않은 테스트 클래스
- `ArchitectureRulesTest`가 그 밖에 막는 것: 엔티티 public setter 등
- `ModularityTest`: 모듈 경계(Spring Modulith)
- `junit-platform.properties`: JUnit이 찾았지만 돌리지 못하는 테스트(발견 경고)를 실패로 친다
- `AcceptanceTest`의 진입 메서드(`api`, `signUp`, `refreshed`, `login`, `clock` 등)는 `final`이라 테스트가 덮어쓸 수 없다

`pr-check`가 PR에 대해 보는 것은 `docs/dev/git.md` "머지"(block 경로와 채점 파일 목록은 `scripts/pr_check.py` 맨 위가 단일 출처). 구현 전 실패는 `/work`가 `scripts/red_check.py`로 본다. 스크립트 시험은 `python3 -I scripts/test_scripts.py`(CI `scripts-test`).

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
- **실패를 일으키는 준비가 지키려는 catch까지 가는지 본다**: 안쪽에서 먼저 잡히면 바깥 catch를 지워도 통과한다. 그 catch를 지웠을 때 실패하는지 확인한다.
- **가짜는 실제의 순서·취소·값을 흉내 낸다**: 가짜가 실제처럼 이벤트를 내지 않거나, 취소를 보지 않거나, 화면이 이미 가진 값과 같은 값을 돌려주면 테스트가 실제 버그를 못 잡는다. 하네스가 의존성을 직접 넣으면 실제 뷰가 넘기지 않아도 통과한다.
- **소스 글자를 맞추는 테스트는 약하다**: 앱 소스의 글자를 세거나 맞추는 테스트는 연결이 빠져도 통과하고, 다른 이름 안의 글자도 세고, 문구를 바꾸면 깨진다. 화면 모델이나 동작으로 확인한다.
- **바뀔 문구·값으로 머지된 테스트를 찾는다**: 기능이 다른 머지된 테스트도 그 문구나 값을 판정하거나 준비에 기댈 수 있다. 바뀔 글자와 보간된 문구(`"\(n)개 남기고"`)의 고정 부분으로 테스트 폴더 전체를 grep하고, 전체 테스트를 돌린다.
- **응답에 필수 칸을 더하면 iOS 테스트가 깨진다**: openapi `required`가 늘어, 그 칸 없는 가짜 본문을 생성 클라이언트로 읽는 머지된 iOS 테스트가 디코딩에서 실패한다. 새 칸을 `@JsonInclude(NON_NULL)` + `@Nullable`로 두거나 가짜 본문을 준비 고침으로 채운다.
- **같은 Gradle 프로젝트에서 테스트를 겹쳐 돌리지 않는다**: 결과 파일과 `build/classes`가 서로 지워져, 테스트 실패가 아닌 빌드 실패(`NoSuchFileException`)가 난다. 서브에이전트도 같다.
- **테스트의 가짜 키는 `fake-`로 시작한다**: 진짜 키 모양이면 GitGuardian이 비밀로 잡고, 값을 바꿔도 PR의 옛 커밋 때문에 계속 빨강이다.
- **iOS: 테스트도 `swift format lint --strict`를 지난다**: 긴 `@Test` 이름이 줄 길이에 걸린다. 테스트 커밋 전에 돌린다. 커밋 뒤에는 그 줄을 고칠 수 없다.
- **iOS: 기기 저장소를 테스트끼리 같이 쓰지 않는다**: `UserDefaults.standard`에 남긴 값은 다음 실행까지 남는다. 값을 보는 테스트는 따로 만든 `UserDefaults(suiteName:)`를 쓴다.
- **iOS: 시뮬레이터·패키지에서 다르게 도는 API**: `FileManager.attributesOfItem`은 파일 보호(`.protectionKey`)를 비워 주니 `URLResourceValues.fileProtection`으로 읽는다. SwiftPM 패키지 테스트는 호스트 앱이 없어 키체인이 `-34018`을 내니 키체인 테스트는 `ChaekmeokjaTests`에 둔다. `ios/Config/Info.plist`는 전처리 줄(`#if`)이 있어 그대로 파싱하면 실패한다.
- **iOS: 생성 클라이언트는 `anyOf: [$ref, null]` 칸을 버린다**: swift-openapi-generator가 오류 없이 빼, 생성 타입으로 그 칸을 읽을 수 없다. `RawJSON.getJSON`으로 읽는다.
- **iOS: "몇 초 안에 참이 되기"를 기다리지 않는다**: 전체 실행에서는 테스트가 함께 돌아 협력 스레드 풀과 디스크가 붐빈다. 혼자 0.1초인 테스트가 7~10초 걸려 2초 한도의 기다림이 깨졌다(CAP-01 V20, MY-02 V12). 기다릴 일이 일어났다는 것을 가짜가 continuation으로 알리게 하고 그것을 기다린다(`UploadGate.arrival()`, `KeyedHighlightListAPI.arrival(query:)`). 오지 않으면 끝나지 않으니 그 테스트에 `.timeLimit(.minutes(1))`을 둔다.

## Worker and iOS

- **worker**: 서버처럼 `pr-check`가 머지한다. CI는 `worker-ci`(ruff, pytest + Testcontainers), 명령은 `worker/CLAUDE.md`.
  - 이름은 `@pytest.mark.display("<상황> → <기대>")`. `conftest.py`가 이것을 JUnit 이름으로 바꾼다.
  - 테스트 커밋은 `worker/tests/`만 바꾼다. 불러올 코드가 없어 모으기에서 실패한 파일은 구현 전 실패로 친다.
  - 판정 줄: `assert`, `raises(`, `@pytest.mark.…`, `def test_`. 있던 테스트 파일에 판정을 끄는 줄(`pytest.skip`·`skipif`·`xfail`, `except`, `suppress(`, `return` 한 줄, `sys.exit(`)을 더하지 않는다. 주석이나 세 따옴표 문자열로 감싸도 판정 줄이 사라진 것으로 본다.
  - 의존성: `pyproject.toml`의 `[project] dependencies`와 `[dependency-groups]`에 더한 패키지는 PR에 이유를 적는다(`pyproject.toml`을 고치면 block).
  - 채점 파일: 워커 `tests/`의 `conftest.py`, `test_boundaries.py`.
- **iOS**: 서버처럼 `pr-check`가 머지한다. CI는 `ios-ci`(개발 Mac의 셀프 호스티드 러너), 명령은 `ios/CLAUDE.md`의 명령 절.
  - Swift Testing만 쓴다. 테스트 파일 하나에 `@Suite` 구조체 하나, 이름은 파일 이름과 같다(`RootModelTests.swift` → `struct RootModelTests`).
  - 이름은 `@Test("<상황> → <기대>")`.
  - 테스트 커밋 뒤에는 있던 테스트 파일의 줄을 바꾸지 않는다. 마지막 인자 뒤 쉼표 하나를 더해도 바뀐 판정 줄이라 block이다. 새 항목은 새 도우미나 새 파일로 더한다.
  - 판정 줄: `#expect`, `#require`, `@Test`, `@Suite`, 기대값 리터럴. 있던 테스트 파일에 판정을 끄는 줄(`.disabled`, `.enabled(if:`, `withKnownIssue`, `return` 한 줄)을 더하지 않는다.
  - 원격 Swift 패키지는 로컬 패키지의 `Package.swift`에만 둔다. PR에 저장소를 `owner/repo`로 적는다(예: `apple/swift-openapi-runtime`). 앱 프로젝트(`.xcodeproj`)에 직접 붙이지 않는다.
  - 채점 파일: ios 폴더의 `.swift-format`, `Chaekmeokja.xctestplan`(목록은 `scripts/pr_check.py`의 `SCORING_FILES`).
