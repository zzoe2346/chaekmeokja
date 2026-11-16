# 테스트

테스트를 쓰고, 고치고, 검사하는 규칙을 모은 곳이다. 서버 명령과 Boot 4 주의는 [`server/CLAUDE.md`](../../server/CLAUDE.md), 위험한 곳의 기준은 [`risk.md`](risk.md), 실제로 찾은 문제는 [`lessons.md`](lessons.md)에 있다.

## Verify is the test

- 기능의 완료 기준(intent의 Done when)과 spec의 Verify가 곧 테스트다. `/design`이 Verify를 쓰고 `verify-reviewer`가 빠진 것을 보며, `/ship`은 그 Verify가 그대로 테스트되고 통과했는지만 본다([`work/README.md`](../work/README.md)).
- `@DisplayName`에 기능 ID(정책을 확인하면 정책 ID도)와 Verify ID를 넣는다. 형식은 `"<기능 ID> <Verify ID> <상황> → <기대>"`.
  예: `@DisplayName("SES-01 V7 이미 열린 세션이 있으면 → 409 SESSION_ALREADY_OPEN")`
  spec의 Verify 줄에 기능 ID 대신 ADR 번호가 붙어 있으면(`V40 (ADR 0013)`) 그것을 앞에 둔다: `"ADR 0013 V40 <상황> → <기대>"`.
- 이름의 첫 낱말은 기능 ID 하나다. `LIB-05·06 V29`처럼 묶으면 첫 낱말이 ID 꼴이 아니라 검사 V가 세지 않는다.
- `/ship`은 `@DisplayName`의 ` V<번호> `로 Verify가 다 테스트됐는지 본다. 이름 글자 전체가 아니라 테스트 클래스와 첫머리의 V 번호로 맞추므로(`scripts/test_names.py`), 이스케이프(`\"`)나 문자열 이어 붙이기를 써도 된다. Verify ID가 없는 옛 형식 spec이면 `"<기능 ID> <상황> → <기대>"`.

## Acceptance tests

- 자리: `server/src/test/java/com/chaekmeokja/acceptance/<패키지>/`. 패키지는 작업 폴더 이름에서 날짜를 빼고 `-`를 지운 것(`2026-11-05-session-reading` → `sessionreading`). 같은 기능의 패키지가 이미 있으면 그것을 쓴다(`user-settings` → `settings`).
- HTTP 요청·응답과 DB로만 확인한다. `acceptance.support` 밖의 서버 클래스를 import하지 않는다.
- 바탕 클래스와 도우미는 `acceptance/support/`:
  - `AcceptanceTest`: 서버, 가입, 시계
  - `ApiAssertions.expectError`: 에러 단언
  - `Concurrently`, `UserTokenQueue`: 동시 요청
- API로 만들 수 없는 사전 상태가 필요하면 이 패키지에 도우미를 두고, 이유를 주석에 적는다.

## Expectations and controls

- **먼저 실패를 본다.** 구현 없이 통과하는 테스트는 아무것도 확인하지 않으니 고친다.
- **기대값은 intent·spec의 고정값이다.** 코드를 돌려 얻은 값이나 코드와 같은 계산으로 만든 값을 쓰지 않는다.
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

`/build`에서 각 층의 첫 `test(` 커밋이 채점 기준이다. 그 커밋은 `server/src/test/`만 바꾼다. 그 뒤에는 이렇게 한다.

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
- 아래 층에서 머지된 테스트의 판정 줄도 지우거나 고치지 않는다.
- 절차는 `/build` "준비 고치기", 검사는 `scripts/ship_check.py`(검사 2)가 한다. 판정 줄 모양의 정규식은 그 파일의 `JUDGMENT`다.
- 기대값이 틀려 보이면 고치지 않는다. `/build` "막혔을 때"대로 한다.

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
- `ErrorCodeDocTest`: `ErrorCode` enum과 `conventions.md` 에러 표
- `junit-platform.properties`: JUnit이 찾았지만 돌리지 못하는 테스트(발견 경고)를 실패로 친다
- `AcceptanceTest`의 진입 메서드(`api`, `signUp`, `refreshed`, `login`, `clock` 등)는 `final`이라 테스트가 덮어쓸 수 없다

`/ship`이 스택에 대해 보는 것(`scripts/ship_check.py`, `scripts/red_check.py`): 테스트 커밋 고정, 고칠 수 있는 곳(허용 목록과 채점 파일 목록은 `ship_check.py` 맨 위가 단일 출처), 마이그레이션, Verify마다 CI에서 실행·통과, 구현 전 실패. 스크립트 시험은 `python3 -I scripts/test_scripts.py`(CI `scripts-test`).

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
  - 새 바탕을 만들면 `spring.datasource.hikari.maximum-pool-size`를 작게(1~4) 둔다. 컨텍스트마다 잡은 연결 풀의 합이 테스트 DB의 연결 상한(100)을 넘으면 뒤 테스트가 연결을 못 얻는다.
  - `@DirtiesContext`를 쓰지 않는다. 닫힌 컨텍스트가 static 컨테이너를 돌려주는 `@Bean`(`TestcontainersConfiguration`)까지 내려, 뒤의 모든 테스트가 DB 연결 거부로 실패한다. 예약 작업을 멈춰야 하면 컨텍스트는 두고 그 작업만 멈춘다.
  - 하위 바탕의 `@DynamicPropertySource`는 부모(`AcceptanceTest`)가 준 같은 키를 덮지 못한다. 덮어야 하면 `OverridingProperties`를 쓴다.
  - 다른 모듈에 같은 단순 이름의 `@Component`가 있으면 빈 이름이 겹쳐 컨텍스트가 뜨지 않는다. 모듈 이름을 붙인 클래스 이름을 쓴다.
- **바깥 HTTP의 재시도**: 클래스패스의 Apache HttpClient(AWS SDK가 끌어옴)는 503에 POST를 1초 뒤 다시 보낸다. 첫 응답을 봐야 하면 `NoRetryApi`로 보낸다.
- **presigned URL은 실제 시각으로 서명된다**: `TestClock`으로 바꿀 수 없고, 같은 초에 다시 서명하면 주소가 같다.
- **실패를 일으키는 준비가 지키려는 catch까지 가는지 본다**: 안쪽에서 먼저 잡히면 바깥 catch를 지워도 통과한다. 그 catch를 지웠을 때 실패하는지 확인한다.
- **iOS: "몇 초 안에 참이 되기"를 기다리지 않는다**: 전체 실행에서는 테스트가 함께 돌아 협력 스레드 풀과 디스크가 붐빈다. 혼자 0.1초인 테스트가 7~10초 걸려 2초 한도의 기다림이 깨졌다(CAP-01 V20, MY-02 V12). 기다릴 일이 일어났다는 것을 가짜가 continuation으로 알리게 하고 그것을 기다린다(`UploadGate.arrival()`, `KeyedHighlightListAPI.arrival(query:)`). 오지 않으면 끝나지 않으니 그 테스트에 `.timeLimit(.minutes(1))`을 둔다.

## Worker and iOS

- **worker**: 서버처럼 `/queue` → `/ship`으로 머지한다. CI는 `worker-ci`(ruff, pytest + Testcontainers), 도구와 명령은 [`worker-foundation` spec](../work/2026-11-05-worker-foundation/spec.md) "도구 PR이 쓸 것".
  - 이름은 `@pytest.mark.display("<기능 ID> V<번호> <설명>")`. `conftest.py`가 이것을 JUnit 이름으로 바꾼다. 검사 V는 `worker/` 기준 모듈 이름(`tests.test_jobs`)을 테스트 클래스로 본다.
  - 테스트 커밋은 `worker/tests/`만 바꾼다. 첫 층의 테스트 커밋에는 `pyproject.toml`이 없어 돌릴 수 없으므로, 구현 전 실패 검사는 그것을 실패로 친다. 불러올 코드가 없어 모으기에서 실패한 파일도 같다.
  - 판정 줄: `assert`, `raises(`, `@pytest.mark.…`, `def test_`. 있던 테스트 파일에 판정을 끄는 줄(`pytest.skip`·`skipif`·`xfail`, `except`, `suppress(`, `return` 한 줄, `sys.exit(`)을 더하지 않는다. 주석이나 세 따옴표 문자열로 감싸도 판정 줄이 사라진 것으로 본다.
  - 의존성: `pyproject.toml`의 `[project] dependencies`와 `[dependency-groups]`에 더한 패키지는 spec `Dependencies:`에 백틱으로 적은 것만(괄호 안 비교 대안은 치지 않는다). ruff·pytest 설정 줄은 자유.
  - 채점 파일: 워커 `tests/`의 `conftest.py`, `test_boundaries.py`. main에 아직 없으면 첫 폴더가 만들 수 있다(NOTE).
- **iOS**: 서버처럼 `/queue` → `/ship`으로 머지한다. CI는 `ios-ci`(개발 Mac의 셀프 호스티드 러너), 명령은 `ios/CLAUDE.md`의 명령 절.
  - Swift Testing만 쓴다. 테스트 파일 하나에 `@Suite` 구조체 하나, 이름은 파일 이름과 같다(`RootModelTests.swift` → `struct RootModelTests`). 검사 V가 파일 이름을 스위트 이름으로 본다.
  - 이름은 `@Test("<기능 ID> V<번호> <설명>")`. 예: `@Test("IOS-01 V1 앱 최소 iOS는 26.0이다")`.
  - 테스트 커밋 뒤에는 있던 테스트 파일의 줄을 바꾸지 않는다. 마지막 인자 뒤 쉼표 하나를 더해도 바뀐 줄이라 검사 2에 걸린다. 새 항목은 새 도우미나 새 파일로 더한다.
  - 판정 줄: `#expect`, `#require`, `@Test`, `@Suite`, 기대값 리터럴. 있던 테스트 파일에 판정을 끄는 줄(`.disabled`, `.enabled(if:`, `withKnownIssue`, `return` 한 줄)을 더하지 않는다.
  - 원격 Swift 패키지는 로컬 패키지의 `Package.swift`에만 둔다. spec `Dependencies:`에 저장소를 `owner/repo`나 주소로 적는다(예: `apple/swift-openapi-runtime`). 앱 프로젝트(`.xcodeproj`)에 직접 붙이지 않는다.
  - 채점 파일: ios 폴더의 `.swift-format`, `Chaekmeokja.xctestplan`(목록은 `scripts/ship_check.py` 맨 위).
