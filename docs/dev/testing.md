# 테스트

테스트를 쓰고, 고치고, 검사하는 규칙을 모은 곳이다. 서버 명령과 Boot 4 주의는 [`server/CLAUDE.md`](../../server/CLAUDE.md), 위험한 곳의 기준은 [`risk.md`](risk.md), 실제로 찾은 문제는 [`lessons.md`](lessons.md)에 있다.

## Verify is the test

- 기능의 완료 기준(intent의 Done when)과 spec의 Verify가 곧 테스트다. `/design`이 Verify를 쓰고 `verify-reviewer`가 빠진 것을 보며, `/ship`은 그 Verify가 그대로 테스트되고 통과했는지만 본다([`work/README.md`](../work/README.md)).
- `@DisplayName`에 기능 ID(정책을 확인하면 정책 ID도)와 Verify ID를 넣는다. 형식은 `"<기능 ID> <Verify ID> <상황> → <기대>"`.
  예: `@DisplayName("SES-01 V7 이미 열린 세션이 있으면 → 409 SESSION_ALREADY_OPEN")`
  spec의 Verify 줄에 기능 ID 대신 ADR 번호가 붙어 있으면(`V40 (ADR 0013)`) 그것을 앞에 둔다: `"ADR 0013 V40 <상황> → <기대>"`.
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
- **동시 요청 순서**: 위 Concurrency.

## Worker and iOS

- 아직 테스트 규칙과 CI가 없다. `/ship`은 `worker/`·`ios/` 변경이 있으면 멈춘다. 각 폴더 `CLAUDE.md`의 명령을 따른다.
