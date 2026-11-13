# 찾은 문제

같은 문제가 다시 날 수 있는 것을 쌓아 두는 곳이다. 적을 때는 어떻게 막을지 정하지 않는다. 같은 종류가 두 줄이 되면 `/queue`가 막는 법(기계 검사, 스킬, 지침)으로 옮기는 PR을 올린다(`/queue` "승격").

- **누가 적나**: `/build`가 끝에 회고하며 적는다. 그 밖에는 흔들리는 테스트를 고치는 PR, 기능 묶음 끝 점검의 `fix/…` PR, 사람이 같은 지적을 두 번째 할 때 그 세션.
- **한 번뿐인 일은 적지 않는다.** 다시 날 수 있는 종류만 적는다.
- 막는 법으로 옮긴 줄은 그때 한 일 칸 끝에 `→ <옮긴 곳>`을 붙인다(예: `→ testing.md Known pitfalls`).

## 목록

| 날짜 | 무엇 | 찾은 곳 | 그때 한 일 |
| --- | --- | --- | --- |
| 2026-11-04 | 동시 요청 테스트가 요청 순서에 따라 가끔 실패한다 | CI (#64) | `acceptance/support/UserTokenQueue`로 모든 요청을 잠금 앞에 세운 뒤 놓는다 (#65) |
| 2026-11-05 | 시계를 액세스 토큰 수명(1시간)보다 많이 움직이는 인수 테스트는 같은 시계를 쓰는 JWT 검사에 막혀 401이 난다. 테스트를 쓰는 쪽이 이를 모른다 | `/build` 2026-11-05-session-reading 단위 1 (V8, V10) | 사람 승인으로 준비 줄만 고쳤다: `AcceptanceTest.refreshed` (단위 1) |
| 2026-11-05 | 입구마다 먼저 하는 조건부 UPDATE(만료 세션 닫기)가 행 잠금 순서를 뒤집어, 다른 경로(책 행 → 세션 행)와 엇갈려 교착할 수 있다 | `/build` 2026-11-05-session-reading 리뷰 (단위 4) | 시작도 책 행을 먼저 잠그게 바꿨다 (단위 5) |
| 2026-11-05 | 동시성 테스트가 버그를 일으킬 수 없는 조합(다른 책끼리)만 골라 옛 코드에서도 통과했다 | `/build` 2026-11-05-session-reading 리뷰 (단위 4) | 같은 책 조합을 더해 옛 순서에서 실패를 확인했다 (단위 5) |
| 2026-11-06 | 테스트가 `@DirtiesContext`로 컨텍스트를 닫으면 static 컨테이너를 돌려주는 `@Bean`(`TestcontainersConfiguration`)도 내려가, 그 뒤의 모든 컨텍스트가 DB 연결 거부로 실패한다. 묶어 돌린 테스트만 보면 드러나지 않는다 | `/build` 2026-11-05-photo-capture 단위 7 (V30, 전체 114개 실패·58분) | 컨텍스트는 두고 예약 작업만 멈추게 준비 줄을 고쳤다 (단위 7) → `testing.md` Known pitfalls |
| 2026-11-06 | 같은 사용자의 두 번째 세션을 여는 테스트가 같은 제목의 책을 다시 더해 409 BOOK_DUPLICATE로 준비에서 막힌다 | `/build` 2026-11-05-photo-capture 단위 6 (V19) | 다른 제목으로 여는 도우미 `startWithNewBook`을 더했다 (단위 6) → `testing.md` Known pitfalls |
| 2026-11-06 | presigned URL 서명은 SDK가 실제 시각으로 해서 테스트 시계로 바꿀 수 없다. 같은 초에 다시 서명하면 주소가 같아진다 | `/build` 2026-11-05-photo-capture 단위 2 (V5) | 서명된 임의 쿼리 값 `upload`를 넣었다 (단위 2) → `testing.md` Known pitfalls |
| 2026-11-06 | plan이 Verify 줄을 "그 동작을 만드는 단위"에 두었는데, 앞 단위가 같은 응답(404·409)을 이미 내서 구현 전에도 통과했다. 테스트를 쓰고 나서야 드러난다 | `/build` 2026-11-05-review-look-back 단위 5 (V19·V21·V43) | 그 API가 처음 생기는 단위 4로 옮겼다 (단위 4) → `/slice` |
| 2026-11-06 | 워커가 쓰는 표의 번호(`idx`)를 배열 자리로 써서, 번호에 빈 곳이 있으면 500이 난다 | `/build` 2026-11-05-review-look-back 리뷰 (단위 1) | 번호로 골라 잇게 고쳤다 (단위 1) |
| 2026-11-06 | 다른 모듈 트랜잭션 안에서 부르는 `@Modifying(clearAutomatically = true)` 삭제가 부른 쪽 엔티티를 떼어 내 변경이 사라진다 | `/build` 2026-11-05-review-look-back 리뷰 (단위 3) | `clearAutomatically`를 뺐다 (단위 3) |
| 2026-11-06 | 실패를 정리하는 호출(장부 `release`)이 다시 실패하면 그 예외가 원래 응답을 가린다 | `/build` 2026-11-05-review-look-back 리뷰 (단위 6) | 정리 예외를 원래 예외에 `addSuppressed`로 붙였다 (단위 6) |
| 2026-11-06 | 클래스패스의 Apache HttpClient(AWS SDK가 끌어옴)가 503 응답에 POST를 1초 뒤 다시 보내, 테스트가 첫 응답(503)을 못 보고 두 번째 요청의 결과를 본다 | `/build` 2026-11-05-action-suggest 단위 1 (V8, V9) | JDK 클라이언트 도우미 `NoRetryApi`로 그 요청만 보냈다 (단위 1) → `testing.md` Known pitfalls |
| 2026-11-06 | 설정이 다른 테스트 바탕(가짜 빈, 프로퍼티)이 늘 때마다 컨텍스트가 하나씩 더 캐시돼, 연결 풀 합이 테스트 DB 연결 상한(100)을 넘어 뒤 테스트가 연결을 못 얻는다 | `/build` 2026-11-05-action-suggest 단위 1 (전체 실행) | 새 바탕의 연결 풀을 작게 뒀다 (단위 1) → `testing.md` Known pitfalls |
| 2026-11-06 | 다른 모듈에 같은 단순 이름의 `@Component`(`SessionsDeletingListener`)를 두면 빈 이름이 겹쳐 컨텍스트가 뜨지 않는다. 모듈 경계 테스트는 이를 잡지 않는다 | `/build` 2026-11-05-action-suggest 단위 8 | 모듈 이름을 붙인 클래스 이름으로 바꿨다 (단위 8) → `testing.md` Known pitfalls, `risk-reviewer` |
| 2026-11-06 | 테스트 준비가 열린 세션이 있는 채로 다음 세션을 시작해 409(사용자당 열린 세션 하나)로 막힌다 | `/build` 2026-11-05-action-suggest 단위 7 (V39) | 준비 순서를 바꿨다(준비 고침, 단위 7) → `testing.md` Known pitfalls |
| 2026-11-06 | 모듈 방향 Verify(ADR 0008)를 마지막 단위에 두었는데, 앞 단위가 그 의존을 이미 만들어 구현 전에도 통과했다 | `/build` 2026-11-05-action-suggest 단위 8 (V59) | report.md Not tested에 적었다 (단위 8) → `/slice` |
| 2026-11-06 | 트랜잭션 밖에서 외부 호출을 하고 결과를 저장하는 흐름에서, 저장 트랜잭션이 실패하면 선점 상태(`generating`)가 풀리지 않고 남는다 | `/build` 2026-11-05-action-suggest 리뷰 (단위 1) | 저장 실패도 내 시도면 되돌리게 고쳤다 (단위 1) |
| 2026-11-06 | 테스트 커밋의 가짜 빈이 구현에서 만들 인터페이스를 구현해, 테스트 커밋만으로는 컴파일되지 않아 `/ship` 구현 전 실패 검사가 돌지 못한다 | `/ship` 2026-11-05-action-suggest #111 | 가짜를 가짜 Anthropic HTTP 서버로 바꿔 테스트 커밋을 다시 썼다(사람 승인으로 강제 푸시) |
| 2026-11-06 | report Not tested의 `V59는`처럼 V 번호 뒤에 한글 조사가 붙으면 `/ship` 검사의 `\bV59\b`가 찾지 못한다 | `/ship` 2026-11-05-action-suggest #118 | 검사가 뒤에 숫자가 아닌 `V<번호>`를 찾게 고쳤다 (#120) |
| 2026-11-06 | 상태 검사와 입력 검사를 서로 다른 시점의 읽기로 해서, 그사이 다른 요청이 커밋하면 상태 오류(409) 대신 입력 오류(422)가 나간다. 동시성 테스트가 10번 중 한 번만 잡아 층마다 CI 결과가 달랐다 | `/ship` 2026-11-05-action-suggest CI (#116, #118, V33) | 상태 행을 잠가 읽게 고쳤다 (action-finish 층) |
| 2026-11-06 | spec이 "highlight가 review의 이벤트를 받는다"고 적었는데, 이미 review → highlight 의존이 있어 받으면 모듈 순환이 된다. 설계 때 이벤트 방향과 기존 의존을 맞춰 보지 않았다 | `/build` 2026-11-05-highlight-my-sentences 단위 4 (V27~V30) | highlight가 자기 이벤트 `HighlightsConfirmed`를 내고 받게 했다 (단위 4) → `/design` |
| 2026-11-06 | 뒤 단위가 앞 단위 테스트의 준비 전제("작업 0개")를 깨, 앞 단위 테스트가 전체 실행에서 실패했다 | `/build` 2026-11-05-highlight-my-sentences 단위 4 (V36·V38·V39) | 앞 테스트에 준비 고침 커밋을 더했다 (단위 4) → `testing.md` Known pitfalls |
| 2026-11-06 | 네이티브 쿼리가 다른 모듈의 표를 JOIN해 모듈 경계를 넘었다. ArchUnit·Modulith 검사는 SQL 문자열을 보지 않는다 | `/build` 2026-11-05-highlight-my-sentences 리뷰 (단위 6) | 공개 ID → 내부 ID를 공개 인터페이스로 받고 자기 표만 세게 고쳤다 (단위 6) → `risk-reviewer` |
| 2026-11-06 | 두 번 읽기(찾기 → `findAllById`) 사이에 행이 사라지면 결과 짝이 어긋나 500이 날 수 있다 | `/build` 2026-11-05-highlight-my-sentences 리뷰 (단위 5) | 없는 행을 걸렀다 (단위 5) |
| 2026-11-06 | 리뷰 서브에이전트가 같은 폴더에서 gradle을 돌려 전체 실행의 결과 파일이 깨졌다 | `/build` 2026-11-05-highlight-my-sentences 단위 1 (전체 실행) | 리뷰어에게 gradle을 돌리지 말라고 넘겼다 → `spec-reviewer`, `risk-reviewer` |
| 2026-11-07 | 테스트 바탕의 하위 클래스가 `@DynamicPropertySource`로 같은 키를 다시 주어도 부모(`AcceptanceTest`)의 값을 덮지 못한다 | `/build` 2026-11-06-reminder-daily-review 단위 5 (V38·V39) | 컨텍스트 초기화기 `OverridingProperties`로 맨 앞에 넣었다 (단위 5) → `testing.md` Known pitfalls |
| 2026-11-07 | 설정이 다른 컨텍스트가 늘어 캐시된 컨텍스트가 테스트 JVM 힙(기본 512MB)을 넘어 `OutOfMemoryError`가 났고, 뒤 테스트가 DB 연결 거부로 함께 실패했다. 묶어 돌린 테스트만 보면 드러나지 않는다 | `/build` 2026-11-06-reminder-daily-review 단위 5 (전체 실행) | 복습 바탕 셋의 설정을 `ReminderSharedSettings` 하나에 모아 컨텍스트 하나로 줄였다(준비 고침, 단위 5). 테스트 힙은 `build.gradle.kts`라 작업 폴더 흐름이 못 고친다 → `testing.md` Known pitfalls, 테스트 힙 PR |
| 2026-11-07 | `HttpConnectTimeoutException`은 `HttpTimeoutException`의 하위 형이라, 요청 시간 초과(갔을 수 있음)를 먼저 잡으면 연결 실패(확실히 안 감)도 같은 쪽으로 간다 | `/build` 2026-11-06-reminder-daily-review 리뷰 (단위 4) | 연결 시간 초과를 먼저 잡았다 (단위 4) |
| 2026-11-07 | 외부 응답을 기다린 뒤 id만으로 행을 지우면, 그사이 같은 id로 다시 등록된 행까지 지운다 | `/build` 2026-11-06-reminder-daily-review 리뷰 (단위 4) | id와 토큰이 같을 때만 지운다 (단위 4) |
| 2026-11-07 | 사용자 묶음을 읽는 쪽이 저장된 값(시간대 문자열) 하나를 못 읽으면 던져, 사용자별 try에 닿기 전에 묶음 전체가 빠진다 | `/build` 2026-11-06-reminder-daily-review 리뷰 (단위 1) | 못 읽는 시간대는 설정의 처음 값으로 본다 (단위 1) |
| 2026-11-07 | 실패를 일으키는 테스트 준비(기기 토큰에 공백)가 안쪽에서 잡혀, 지키려던 바깥 catch(사용자별 try)를 지나지 않는다. catch를 지워도 통과한다 | `/build` 2026-11-06-reminder-daily-review 리뷰 (단위 3, V41) | report.md Not tested에 적었다 (단위 3) → `testing.md` Known pitfalls |
| 2026-11-07 | plan이 Verify 줄을 "그 동작을 다듬는 단위"에 두었는데, 앞 단위의 뼈대(선점, 기본 본문, 200이면 sent)가 이미 그 동작을 해 구현 전에도 통과할 뻔했다. 같은 종류가 두 번째다 | `/build` 2026-11-06-reminder-daily-review 단위 3 | 뼈대를 만드는 단위 3으로 V를 옮겼다(report Changes) → `/slice` |
| 2026-11-08 | spec이 작업 폴더가 만들 파일로 적은 것을 도구 PR이 채점 파일로 정해, 스택이 그 파일을 만들 수 없었다(검사 3). `/slice`에서야 드러났다 | `/queue` 2026-11-08-ios-foundation `/slice` | 두 파일을 폴더 없는 PR #149로 먼저 머지했다 |
| 2026-11-08 | Xcode 테스트 계획이 가리킨 로컬 패키지 테스트는, 패키지 폴더가 프로젝트 파일 목록에 없으면 오류 없이 빠진다. 결과에 테스트가 없어도 `TEST SUCCEEDED` | `/slice` 2026-11-08-ios-foundation 시제품 | `Packages` 그룹에 넣었고 `ios/CLAUDE.md`에 적었다 (단위 1) |
| 2026-11-08 | 검사 red가 첫 iOS 층(테스트 커밋에 앱 프로젝트가 없음)을 "테스트가 돌지 않았다"로 FAIL을 냈다. 빌드 실패를 출력 문구(`BUILD FAILED`)로만 알아봤다 | `/ship` 2026-11-08-ios-foundation (#151) | 오탐 고침 #153: 프로젝트가 없으면 빌드 실패로 친다 |
| 2026-11-08 | 테스트 폴더에 둔 구현 파일(문서 만들기 설정)을 다음 층 구현 커밋이 고치면 `/ship` 검사 2(구현 커밋이 있던 테스트 파일을 고침)에 걸린다 | `/build` 2026-11-08-common-openapi-export 단위 2·3 | 단위마다 새 설정 파일로 나눴다. 첫 층에서 다음 층이 고칠 파일을 테스트 폴더에 두지 않는다 |
| 2026-11-08 | 서버 테스트 커밋은 아래 층 의존성으로 컴파일돼야 한다(`red_check.py`는 Java 컴파일 실패를 종료 2로 본다). 다음 층 테스트가 쓸 라이브러리는 앞 층 구현 커밋에서 미리 더해야 한다 | `/slice` 2026-11-08-common-openapi-export | 검증기 의존성을 단위 1에서 더했다 |
| 2026-11-08 | 같은 Gradle 프로젝트에서 테스트를 두 개 겹쳐 돌리면 결과 파일과 `build/classes`가 서로 지워져, 테스트 실패가 아닌 빌드 실패·클래스 읽기 실패가 난다 | `/build` 2026-11-08-common-openapi-export (서브에이전트와 겹침) | 서브에이전트에게 전체 실행 중에는 Gradle을 돌리지 말라고 했다 |
| 2026-11-08 | springdoc 기본 스키마 이름은 짧은 이름이라 다른 응답의 같은 이름 안쪽 record(`MeResponse.Agreements`, `AppConfigResponse.Agreements`)가 한 스키마로 합쳐진다. 기본 operationId는 `_1`이 붙어 컨트롤러를 더하면 밀린다 | `/build` 2026-11-08-common-openapi-export 단위 1 | 이름에 바깥 타입을, operationId에 컨트롤러 이름을 붙였다 |
| 2026-11-08 | iOS 컴포넌트의 누르기와 접근성 동작을 뷰 탐색 라이브러리 없이 `Parts` 값의 클로저로만 확인해, 뷰가 그 값을 버튼에 잇지 않아도 통과한다. 다섯 층 리뷰에서 매번 지적됐다 | `/build` 2026-11-08-ios-components 리뷰 (단위 2~5) | report.md Not tested와 사람 확인(컴포넌트 보기)에 맡겼다 |
| 2026-11-08 | `test-writer` 지침이 서버(HTTP·DB) 기준이라, iOS 단위에서는 테스트가 쓸 공개 이름을 부르는 쪽이 넘겨야 했다. Swift 테스트의 `CGSize(height: .greatestFiniteMagnitude)`는 CGFloat·Double 모호로 컴파일되지 않아 준비 고침이 한 번 필요했다 | `/build` 2026-11-08-ios-components 단위 2 | `CGFloat.`을 붙이는 준비 고침 커밋 (단위 2) → `test-writer` "iOS와 워커", `/build` 테스트 쓰기 |
| 2026-11-08 | 시뮬레이터 패널 접근이 허락되지 않으면 화면을 눌러 들어가야 하는 디버그 화면은 찍을 수 없다. `simctl`로는 실행과 첫 화면 찍기까지만 된다 | `/build` 2026-11-08-ios-components 단위 5 | report.md Not tested에 사람 확인 필요로 적었다 |
| 2026-11-08 | spec이 고치라고 한 `.github/workflows/`·`scripts/` 파일을 `/ship` 검사 3이 작업 폴더 스택에서 막는다. `/design`·`verify-reviewer`가 이를 모르고 "채점 파일이 아니다"라고 적었다 | `/build` 2026-11-08-ios-api-client 단위 1 | 같은 바이트의 폴더 없는 PR #175로 나누고 report.md `Stopped:`에 남겼다 |
| 2026-11-08 | SwiftPM 패키지 테스트는 호스트 앱이 없어 키체인이 `-34018`을 낸다 | `/build` 2026-11-08-ios-api-client 단위 2 (V16) | spec Decisions대로 테스트를 `ChaekmeokjaTests`로 옮겼다 |
| 2026-11-08 | 서브에이전트가 패키지 폴더에서 `swift build`를 돌려 `.build/`와 패키지 `Package.resolved`가 생기고, `git add -A`에 300개 파일이 들어갔다 | `/build` 2026-11-08-ios-api-client 단위 5 | 스테이징에서 빼고 #175에서 `.gitignore`에 `ios/**/.build/`를 더했다 |
| 2026-11-09 | swift-openapi-generator가 `anyOf: [$ref, null]` 속성(`MeResponse.agreements`, `LibraryResponse.todayReview`)을 오류 없이 빼, 생성 타입으로는 그 값을 읽을 수 없다 | `/build` 2026-11-08-ios-start-library 단위 1 | 같은 인증 미들웨어를 타는 원시 JSON 읽기 `RawJSON.getJSON`을 더했다 (단위 1) |
| 2026-11-09 | 시뮬레이터의 `FileManager.attributesOfItem`은 파일 보호(`.protectionKey`)를 비워 줘, 보호 등급을 보는 테스트가 구현과 상관없이 실패한다. `URLResourceValues.fileProtection`은 값을 준다 | `/build` 2026-11-08-ios-start-library 단위 4 (V26) | 준비 고침으로 읽는 줄만 바꿨다 (단위 4) |
| 2026-11-09 | 다음 단위 test-writer가 미리 쓴 테스트 파일(추적 안 됨)이 작업 트리에 있으면, 동기화 폴더라 앞 단위 빌드에 들어가 테스트가 컴파일되지 않는다 | `/build` 2026-11-08-ios-start-library 단위 1~6 | 앞 단위를 돌리는 동안 스크래치 폴더로 옮겨 두었다 |
| 2026-11-09 | `test-writer`가 쓰는 동안 같은 작업 트리에 구현 초안을 두면, 테스트가 초안의 모양(인자 수)을 따르고 "모듈이 없어 실패"를 볼 수 없게 된다 | `/build` 2026-11-05-worker-foundation 단위 1 | 초안을 치우고 구현 전 실패를 따로 돌려 봤다. 뒤 단위는 테스트가 끝날 때까지 구현을 두지 않았다 |
| 2026-11-09 | `test-writer` 지침이 서버(HTTP·DB) 기준이라, 워커 단위에서도 테스트가 쓸 공개 이름(생성자, 메서드, 돌려받는 속성)을 부르는 쪽이 넘겨야 했다(iOS에 이어 두 번째) | `/build` 2026-11-05-worker-foundation 단위 1~5 | 단위마다 브리프에 공개 이름과 "있던 support 줄은 바꾸지 않고 덧붙이기만"을 적었다 → `test-writer` "iOS와 워커", `/build` 테스트 쓰기 |
| 2026-11-09 | 구현 내부를 몽키패치하지 않고 "쓰기 중 예외"·"검사 뒤 끼어든 INSERT"를 만들려면 DB 트리거(유니크 위반은 `dblink`로 다른 트랜잭션에서 넣기)가 필요했다 | `/build` 2026-11-05-worker-foundation 단위 2·3·4 (V9, V30, V47, V49) | 테스트 안에서 트리거를 만들고 `finally`에서 지웠다 |
| 2026-11-09 | 화면 모델 테스트 하네스가 의존성(사진 로더)을 직접 넣어, 실제 뷰가 그 의존성을 모델에 넘기지 않아도 통과했다. 앱에서는 사진이 늘 회색이었다 | `/build` 2026-11-08-ios-my-sentences 리뷰 (단위 4) | 뷰에서 `appModel.photoLoader`를 넘기고, 없으면 실패 문구로 보이게 고쳤다 (단위 4) |
| 2026-11-09 | 테스트는 고정 시계로 서명 주소 만료를 준비했는데, `AppModel`이 만든 로더는 실제 시계를 써 "만료"로 보고 주소를 한 번 더 받았다 | `/build` 2026-11-08-ios-my-sentences 단위 4 (V21) | 실제 시계 기준으로 준비하는 준비 고침 (단위 4) |
| 2026-11-09 | 요청 중 중복을 화면 상태(`.loading`)로만 막으면, 시트를 닫아 상태가 되돌아간 뒤 다시 누를 때 첫 요청이 아직 돌고 있어 두 번 나간다. 횟수를 세는 API(AI로 고치기)에서 두 리뷰가 같이 짚었다 | `/build` 2026-11-08-ios-my-sentences 리뷰 (단위 6) | 요청 중 표시를 상태와 따로 두고, 다시 연 시트가 도는 결과를 받게 했다 (단위 6) |
| 2026-11-09 | "로그인 전이면 미뤄 둔다"를 "`.main`이 아니면 미뤄 둔다"로 짜면, 이미 로그인 화면에서 누른 푸시도 미뤄져 다음 계정이 로그인할 때 열린다. 버리는 때를 "그 상태로 바뀔 때"로만 잡아 생긴 틈이다 | `/build` 2026-11-08-ios-my-sentences 리뷰 (단위 8) | 상태별로 미룰지 버릴지 나눴다 (단위 8) |
| 2026-11-09 | 앱 대리자가 받은 콜백(푸시 탭)을 `WindowGroup`의 `.task`에서 넣는 약한 참조로 넘기면, 꺼진 앱을 푸시로 열 때 그 전에 온 탭이 소리 없이 버려진다 | `/build` 2026-11-08-ios-my-sentences 리뷰 (단위 8) | 대리자가 들고 있다가 참조를 넣을 때 넘긴다 (단위 8) |
| 2026-11-09 | test-writer에게 넘긴 생성자 인자 순서가 실제와 달라 메시지로 고쳤다. 기본값 있는 인자를 끝에 더해 가는 화면 모델에서 iOS 공개 이름 넘기기가 다시 어긋났다 | `/build` 2026-11-08-ios-my-sentences 단위 5 | 실제 init 줄을 읽어 순서 그대로 넘겼다 (단위 5~9) → `test-writer` "iOS와 워커", `/build` 테스트 쓰기 |
| 2026-11-09 | spec Verify의 대조군이 앞 폴더에서 머지된 패키지 테스트(① V31 `details: null` 409 → `APIError.server`)와 같은 입력에 반대 결과를 요구했다. `/design`·`verify-reviewer`는 있던 테스트 판정을 보지 않아, 단위 6 test-writer에서야 드러났다 | `/build` 2026-11-09-ios-actions-books 단위 6 (V32) | 있던 판정을 두고 `details.bookId`가 있을 때만 새 오류를 던지게 정해 report Changes에 적었다 (단위 6) → `/design` Verify 쓰기, `verify-reviewer` Conflict, `/slice`·`/build` 먼저 머지 |
| 2026-11-09 | spec이 "돌아오면 해보기 칸만 다시 부른다"고 정해, 다른 화면에서 지운 뒤 책 상세의 개수·문장 줄이 옛 값으로 남는다. 테스트(V30)가 "책 요청은 다시 안 감"을 판정해 구현에서 넓힐 수 없었다 | `/build` 2026-11-09-ios-actions-books 리뷰 (단위 4) | kept로 report Risk decisions에 적었다 (단위 4) |
| 2026-11-09 | spec이 앞 폴더 동작을 바꾸는데(①의 "독서 시작 → 책 추가 시트"를 책 고르기로), 머지된 테스트 5개가 그 옛 동작을 판정했다. `/design`·`verify-reviewer`·`/slice` 모두 있던 테스트를 보지 않아 단위 2 구현 뒤에야 드러났다(같은 종류 두 번째) | `/build` 2026-11-09-ios-reading-session 단위 2 | 서재 준비만 바꾸는 폴더 없는 PR #218로 나누고 `Stopped:`에 남겼다 → `/design` Verify 쓰기, `verify-reviewer` Conflict, `/slice`·`/build` 먼저 머지 |
| 2026-11-09 | 응답 record에 필수 칸을 더하면 openapi `required`가 늘어, 그 칸 없는 JSON을 생성 클라이언트로 읽는 머지된 iOS 테스트(IOS-12 V4)가 디코딩에서 깨진다 | `/build` 2026-11-09-ios-reading-session 단위 1 (V60) | 그 칸을 `@JsonInclude(NON_NULL)` + `@Nullable`로 필수가 아니게 두었다 (단위 1) |
| 2026-11-09 | plan이 뒤 단위에 둔 Verify(V34·V69 갈 곳 없는 사진 지우기, V25 다시 찍기 한도)가 앞 단위 구현만으로 통과할 수 있었다. `/slice`는 단위마다 "구현 없이 빨강인가"를 보지 않는다 | `/build` 2026-11-09-ios-reading-session 단위 4·12 | 처음 빨강이 되는 층으로 테스트를 옮기거나, 새 화면 모델 이름을 거치게 interface를 짰다 (report Changes) → `/slice` iOS·워커 처음 생기는 것 |
| 2026-11-09 | Swift 6에서 MainActor 화면 모델을 nonisolated async 기다림 도우미의 클로저로 넘겨 sending 오류로 테스트가 컴파일되지 않았다 | `/build` 2026-11-09-ios-reading-session 단위 8 (V35) | 테스트 파일 안에 `@MainActor` 기다림 도우미를 두고 test 커밋을 고쳤다 (단위 8) → `test-writer` "iOS와 워커" |
| 2026-11-09 | 다시 부르기가 실패하면 마지막 받은 시각을 고치지 않아, 틱마다 다시 요청하는 폭주가 생겼다. 테스트는 성공 경로만 보았다 | `/build` 2026-11-09-ios-reading-session 리뷰 (단위 9) | 실패해도 시각을 적게 고쳤다 (단위 9) |
| 2026-11-08 | 검사 2가 준비 고침 커밋의 `@TestPropertySource` 줄을 판정 줄로 봤다. `JUDGMENT`의 `@Test`에 단어 경계가 없었다 | `/ship` 2026-11-08-common-openapi-export (#156) | 오탐 고침 #171: `@Test\b`로 바꾸고 회귀 시험을 넣었다 |
| 2026-11-08 | 검사 red와 V가 swift-format이 `@Test(` 다음 줄로 감싼 긴 이름을 읽지 못해, 더한 테스트를 모자라게 셌다(#178 2/4, #179 1/8). `test_names`가 한 줄에서만 이름을 읽었다 | `/ship` 2026-11-08-ios-api-client (#181) | 오탐 고침 #183: 여는 괄호로 끝난 줄을 다음 줄과 이어 읽고 회귀 시험을 넣었다 |
| 2026-11-09 | 테스트 커밋 뒤 커밋이 있던 Swift 테스트 도우미 줄 끝에 쉼표를 더해, 새 줄만 더한 셈인데도 `/ship` 검사 2에 걸렸다 | `/ship` 2026-11-09-ios-actions-books (#212, #213) | 테스트 커밋을 새 줄만 더하게 다시 썼다 → `test-writer`, `testing.md` "Worker and iOS" |
| 2026-11-09 | 테스트 이름을 `LIB-05·06 V29`처럼 ID를 묶어 써서 검사 V가 V29를 세지 않았다(첫 낱말이 ID 꼴이 아님) | `/ship` 2026-11-09-ios-actions-books | 이름을 `LIB-05 V29`로 바꿨다 → `test-writer`, `testing.md` "Verify is the test" |
| 2026-11-09 | `xcodebuild test`가 2시간 넘게 CPU 0%로 멈췄다. 앞 실행이 남긴 `testmanagerd`(시뮬레이터 안과 호스트)가 잡고 있었다 | `/build` 2026-11-09-ios-reading-session 단위 2 | 시뮬레이터를 껐다 켜고 `timeout 1800`으로 다시 돌렸다 → `ios/CLAUDE.md` 명령, `red_check.py` 시간 한도 |
| 2026-11-09 | worktree와 red 검사의 임시 worktree마다 DerivedData 폴더가 생겨 108개, 19GB 넘게 쌓였다 | 2026-11-09 회고 | 옛 폴더를 지웠다 → `ios/CLAUDE.md` `-derivedDataPath`, `red_check.py` |
| 2026-11-09 | 폴더 세션 안의 `gh stack push`(이력을 다시 쓴 스택)와 오탐 고침 PR의 `gh pr merge`가 자동 모드 권한 검사에 막혀, 사람이 대신 시켜야 했다 | `/ship` 2026-11-09-ios-actions-books, `/queue` #233 | 지휘 세션이 사용자 지시로 대신 실행했다 → `.claude/settings.json` 허용 규칙(사람이 더함) |
| 2026-11-09 | 폴더 세션이 "CI를 기다리는 중"이라고만 남기고 턴을 끝내, 기다리는 명령이 없어 두 번 다시 깨워야 했다 | `/ship` 2026-11-09-ios-reading-session | 지휘 세션이 CI 끝을 보고 메시지로 깨웠다 → `/ship` CI 기다리기 |
| 2026-11-09 | 10:58 UTC부터 모든 Actions 실행이 잡 0개 `startup_failure`로 끝났다. 무료 분(2,000분)은 11-06에 다 썼고 결제가 실패한 상태였다. GitHub 상태 페이지는 정상이었다 | `/ship` 2026-11-09-ios-reading-session | 사용자가 결제 수단을 고치고, PR 본문을 다시 저장해 CI를 새로 띄웠다 → `git.md` CI 러너, `/ship` CI가 시작하지 못하면 |
| 2026-11-09 | 검사 V가 서버 테스트 결과를 맨 위 층 CI에서만 받는데, 서버를 바꾼 층은 아래 층(#220)뿐이라 맨 위에서 server-test가 건너뛰어 종료 2로 멈췄다 | `/ship` 2026-11-09-ios-reading-session (#232) | 오탐 고침 #233: 쪽마다 그쪽을 마지막으로 바꾼 층의 결과를 받는다 |
| 2026-11-09 | test-writer가 쓴 Swift 테스트 파일이 `swift format lint --strict`의 줄 길이에 걸렸다. 테스트 커밋을 올리기 전에 알아 고쳤다 | `/build` 2026-11-09-ios-settings 단위 3 | 푸시 전이라 테스트 커밋을 포맷해 고쳐 썼다 (단위 3) |
| 2026-11-09 | 낙관적으로 바꾼 화면 값과 가짜 응답 값이 같아, 마지막 응답이 화면에 반영되는지 테스트가 가르지 못했다 | `/build` 2026-11-09-ios-settings 리뷰 (단위 2, V11·V11b) | 응답이 다른 값을 돌려주는 `SettingsChangeOrderTests`를 더했다 (단위 2) |
| 2026-11-09 | 머지된 MY-02 V12(`MySentencesFilterTests`)가 전체 실행에서만 가끔 실패한다(따로 돌리면 통과) | `/build` 2026-11-09-ios-settings 전체 실행 | 고치지 않고 report Read first에 적었다 |
| 2026-11-09 | plan이 Verify를 판정이 처음 생기는 단위에 두었는데, 테스트가 확인할 이름(권한·등록 자리)이 다음 단위에서야 생겨 그 단위에서 쓸 수 없었다 | `/build` 2026-11-09-ios-settings 단위 2 (V8) | V8을 단위 3으로 옮겼다 (단위 3) |
| 2026-11-09 | 가짜 API가 실제 `APIService`처럼 `AuthEvent.loggedOut`을 내지 않아, 이벤트가 먼저 상태를 지우는 실제 순서를 테스트가 보지 못했다(잡아 둔 큐를 걷어내도 통과) | `/build` 2026-11-09-ios-settings 리뷰 (단위 6, V28) | 이벤트를 먼저 넣는 `AccountDeleteEventOrderTests`를 더했다 (단위 6) |
| 2026-11-10 | test-writer가 쓴 `@Test` 이름이 120자를 넘어 `swift format lint --strict`에 걸렸다. 11-09에 이어 다시 생겼다 | `/build` 2026-11-10-ios-action-summary 단위 1·2 | 푸시 전이라 이름을 줄여 테스트 커밋을 고쳐 썼고, 뒤 단위 지시에 "lint 통과"를 넣었다 → `test-writer`에 lint 확인을 넣을 것 |
| 2026-11-10 | 화면 모델이 `.task` 취소를 실패로 처리하고 한 번만 부르는 가드 때문에 다시 뜬 화면이 불러오지 않을 수 있었다 | `/build` 2026-11-10-ios-action-summary 리뷰 (단위 5) | 취소면 실패로 두지 않고 가드를 되돌렸다 (단위 5) |
| 2026-11-10 | spec의 "고칠 머지된 테스트"가 준비 줄이 아니라 판정 줄(머리 문구 `header == "오늘의 복습"`)과 부딪혔다. `/build`는 준비만 고치는 폴더 없는 PR을 열 수 있어, 판정 줄을 지우는 #255는 사람 확인을 기다렸다 | `/build` 2026-11-10-ios-library-refresh 시작 조건 | 판정 두 줄을 지우고 새 값은 이 폴더 V9가 판정하게 했다(사람 "진행해"로 머지) |
| 2026-11-10 | spec이 화면에 쓸 컴포넌트로 DesignSystem 안에서만 보이는 타입(`SentenceText`, internal)을 적어, 앱에서 부를 수 없었다 | `/build` 2026-11-10-ios-library-refresh 단위 1·3 | 같은 글자 규칙의 공개 `.sentenceStyle`을 쓰고 report Assumptions에 적었다 |
| 2026-11-10 | `git grep` 0줄을 판정하는 Verify(V16)가 main에서도 이미 0줄이라, 구현 전 실패는 같은 테스트 파일의 다른 테스트가 컴파일되지 않는 것에만 기댔다 | `/build` 2026-11-10-ios-library-refresh 단위 3 | 새 이름을 부르는 테스트와 한 파일에 두고 report Not tested에 적었다 → `/design` Verify 쓰기 "지금도 맞는 줄", `/build` 2 |
| 2026-11-12 | 받는 쪽(워커)만 검사하는 규칙(단어 글을 이으면 줄 글)이 있어, 보내는 쪽(앱)이 겹친 공백이 있는 줄을 그대로 보내면 서버는 받고 워커가 조용히 버릴 수 있었다 | `/build` 2026-11-11-worker-device-ocr 리뷰 (단위 4) | 앱이 줄 글을 단어 글로 다시 만들게 고쳤다 (단위 4) |
| 2026-11-12 | 등록 422를 갈 곳 없는 사진으로 보고 폴더째 지우는 있던 처리에, 새 선택 칸(`clientOcr`)이 들어가 그 칸 하나 때문에 사진을 잃을 수 있었다 | `/build` 2026-11-11-worker-device-ocr 리뷰 (단위 5) | 그 칸을 빼고 한 번 더 등록하게 고쳤다 (단위 5) |
| 2026-11-12 | 큐를 다시 읽을 때 사진 폴더의 모르는 파일을 지우는 있던 정리가, 새로 둔 파일(`ocr.json`)을 앱을 다시 켤 때 지웠다. V20 테스트가 잡았다 | `/build` 2026-11-11-worker-device-ocr 단위 5 | 남길 파일 목록에 더했다 (단위 5) |
| 2026-11-12 | Verify가 앞 폴더·준비 PR로 이미 맞아 구현 전에도 통과했다(CAP-05 V7 같은 키 지문, WRK-08 V16 `pyobjc` 표시, WRK-09 V14 두 인자). 11-10에 이어 다시 생겼다 | `/build` 2026-11-11-worker-device-ocr 단위 1·2·3 | report Not tested에 이유를 적었다 → `/design` Verify 쓰기 "지금도 맞는 줄", `/build` 2 |
| 2026-11-12 | 다음 단위 테스트를 미리 쓰게 test-writer를 함께 돌리자, 그 파일이 앞 단위 빌드를 컴파일 실패로 막아 테스트 파일을 잠시 밖으로 옮겨 돌렸다 | `/build` 2026-11-11-worker-device-ocr 단위 4 | 앞 단위 검증 뒤에 다음 단위 테스트를 들였다 |
| 2026-11-12 | 화면 `.task(id:)` 안에서 끝까지 해야 하는 async 일(`enqueue`)을 직접 await했다. 확정이 `card`를 바꿔 그 작업이 취소되고, 새로 넣은 취소를 보는 호출(Vision `perform`)이 멈춰 기기 OCR 없이 등록됐다. 가짜 인식기는 취소를 보지 않아 테스트가 놓쳤다 | iPhone 확인 (2026-11-11-worker-device-ocr 머지 뒤) | 큐 안에서 OCR을 `Task { … }.value`로 취소와 뗐고, 취소를 보는 가짜 인식기로 회귀 테스트를 더했다 |
| 2026-11-12 | spec이 "고칠 머지된 테스트: 없음"이라 했지만 맥 전용(`@on_mac`) ANL-06 V1이 새 기본값에서 실패했다. 합성 밑줄이 의도보다 길어 옛 몫 0.5에서만 빠졌다. `/design`이 Linux에서 건너뛰는 테스트를 돌려 보지 않았다 | `/build` 2026-11-12-worker-mark-detection | 준비 고침 커밋으로 밑줄 끝만 줄였다 |
| 2026-11-12 | 지금 있는 조건을 지키는지 보는 대조 Verify(V14 색 펜 밑줄)가 구현 전에도 통과했다. 11-10·11-12에 이어 다시 생겼다 | `/build` 2026-11-12-worker-mark-detection | report Not tested에 적었다 → `/design` Verify 쓰기 "지금도 맞는 줄", `/build` 2 |
| 2026-11-12 | 두 번 누르기를 막으려고 저장 시작에서 카드를 먼저 지우자, 저장이 끝나기 전 구간에 다른 버튼(위 닫기, 셔터)이 "카드 없음"을 보고 끼어들어 쓰기가 실패하면 사진을 잃을 수 있었다. 리뷰 두 갈래가 함께 잡았다 | `/build` 2026-11-12-ios-capture-confirm 리뷰 (단위 1) | 저장 중 표시(`isSaving`)를 두고 닫기는 저장 뒤로 미루고 셔터를 막았다 (단위 1) |
| 2026-11-12 | 리뷰 지적을 고친 것(저장 중에도 원본 보기를 열어 둠)이 그 안의 버튼을 살려 두어, 다시 한 리뷰에서 새 회귀(저장 중 "다시 찍기")로 돌아왔다 | `/build` 2026-11-12-ios-capture-confirm 다시 한 리뷰 (단위 2) | 한 줄 가드로 막고 report에 적었다 (단위 2) |
| 2026-11-12 | test-writer가 쓴 테스트 파일의 `@Test` 한 줄이 `swift format lint --strict`(줄 길이)에 걸렸는데 테스트 커밋 뒤 전체 확인에서야 보였다. 커밋 뒤에는 그 줄을 고칠 수 없다(검사 2) | `/build` 2026-11-12-ios-detail-tidy 단위 2 | 푸시 전이라 그 테스트 커밋을 `swift format`대로 다시 썼다 |
| 2026-11-12 | 테스트 커밋을 `--amend`로 고치자, 미리 `git rm`으로 올려 둔 구현 삭제(앱 파일 두 개)가 테스트 커밋에 섞였다. 그대로 두면 검사 2(테스트 커밋이 테스트 밖을 바꿈)에 걸린다 | `/build` 2026-11-12-ios-detail-tidy 단위 2 | `reset --soft`로 풀고 삭제를 빼서 다시 커밋했다 |
| 2026-11-12 | 화면 연결(세션 닫힘 → 다시 부르기, 배경 이음새)을 앱 소스 글자 대조로만 Verify에 둬서, 리뷰가 "연결이 빠져도 통과"를 Medium으로 냈다 | `/build` 2026-11-12-ios-detail-tidy 리뷰 (단위 1, 4) | kept, 시뮬레이터 QA로 봤다 |
| 2026-11-13 | 앱 소스 전체에서 문구 개수를 정확히 세는 머지된 테스트(`CopyWordingTests` "고친 내용 버리기" `== 4`)를, 같은 문구를 쓰는 새 화면이 깨뜨렸다. spec의 "고칠 머지된 테스트"가 화면별 테스트만 보고 문구를 세는 테스트는 찾지 않았다 | `/build` 2026-11-13-ios-edit-flow 단위 2 | 판정을 `>= 4`로 바꾸는 폴더 없는 PR #310을 사람이 먼저 머지했다 |
| 2026-11-13 | 요청 중 다시 보내기 막기가 뷰의 `@State`에만 있어, 시트를 닫았다 열면 사라져 같은 요청이 겹쳐 나갈 수 있었다(원본 보기 쪽수 저장) | `/build` 2026-11-13-ios-edit-flow 리뷰 (단위 3) | 모델이 사진별 요청 중을 기억해 막고 테스트를 더했다 (단위 3) |
| 2026-11-13 | VoiceOver 안내를 `.onChange(of: 띠 글)`에 걸어, 같은 글의 띠가 이어지면 다시 읽지 않았다 | `/build` 2026-11-13-ios-edit-flow 리뷰 (단위 4) | 띠마다 느는 번호(`bannerSerial`)의 바뀜에 걸었다 (단위 4) |
| 2026-11-13 | 리뷰 지적을 고친 뒤 더한 테스트는 구현 다음에 써서 구현 전 실패를 보지 못했다(한 스택에서 두 번) | `/build` 2026-11-13-ios-edit-flow 단위 3, 4 | report Not tested에 적었다 |
| 2026-11-13 | 메뉴 순서·뷰 연결(V10, V13)을 소스 글자 대조로만 Verify에 둬서 리뷰가 다시 Medium으로 냈다. 11-12에 이어 두 번째다 | `/build` 2026-11-13-ios-edit-flow 리뷰 (단위 2, 3) | 해보기 메뉴는 순서·연결 소스 테스트를 더했고 나머지는 kept, 시뮬레이터 QA |
| 2026-11-13 | 전체 iOS 테스트에서 `MySentencesFilterTests` "MY-02 V12"(요청 순서)가 한 번 실패했고 그 스위트만 다시 돌리면 통과했다 | `/build` 2026-11-13-ios-edit-flow 단위 3 | 고치지 않고 report Changes에 적었다 |
| 2026-11-13 | spec의 "고칠 머지된 테스트" 13개 파일이 모두 판정 줄이라, 준비 줄만 고치는 폴더 없는 PR로는 못 바꿨다. 옛·새 문구를 둘 다 받게 한 PR(#317)로 풀었고, 리뷰가 세 층에서 "되돌림을 못 잡음"을 Low로 냈다 | `/build` 2026-11-13-ios-copy-tidy 시작 조건, 리뷰 (단위 2, 3) | 사람이 #317을 머지했다. 정확한 새 문구는 스택 Verify가 보고, 머지된 판정 좁히기는 후속으로 남겼다 |
| 2026-11-13 | spec "규칙 줄"이 옛 말을 괄호로 적었는데("넘기기" 쓰지 않음) 같은 spec의 V19는 그 문서에서 옛 말 0번을 요구했다. verify-reviewer가 spec 안의 이 모순을 잡지 못했다 | `/build` 2026-11-13-ios-copy-tidy 단위 4 | 옛 말 없이 쓸 말만 적고 report Read first에 올렸다 |
| 2026-11-13 | PR 본문 Review focus의 `Changed expectations: none` 뒤에 설명을 붙였다가 /ship 검사 6에 걸렸고, 설명을 다음 줄로 옮기자 미정 줄로 읽혀 또 걸렸다 | `/ship` 2026-11-13-ios-edit-flow 검사 6 | 설명 줄을 지웠다(내용은 report Changes에 있음) |
| 2026-11-13 | spec의 "고칠 머지된 테스트: 없음"은 앞 폴더(copy-tidy)가 머지되기 전에 쓰였다. 그 뒤 머지된 대조군 2줄(ReviewView `Button("건너뛰기")`, `Text("소화 중")`)이 단위 1과 부딪혀 폴더 없는 PR(#324)이 또 필요했다. `/slice`는 depends 폴더가 머지된 뒤 그 테스트를 다시 훑지 않는다 | `/build` 2026-11-13-ios-ds-components 단위 1 | 옛·새 모양을 합쳐 세게 고친 #324를 먼저 머지하게 했다 |
| 2026-11-13 | spec이 새로 열 이름(`ReviewModel.progress`, `ReviewProgress`)을 정했는데 둘 다 이미 있었다(서버 진행 속성, APIClient 타입). test-writer가 컴파일 충돌로 잡았다 | `/build` 2026-11-13-ios-ds-components 단위 1 | `digestProgress`·`ReviewDigestProgress`로 바꾸고 report Assumptions에 적었다 |
| 2026-11-13 | 소스 글자 대조 Verify(V16 "상한 2번", V12 "다크 환경 1번 이상")가 붙은 자리를 보지 않아 리뷰가 다시 Medium으로 냈다. 11-12, 11-13 edit-flow에 이어 세 번째다 | `/build` 2026-11-13-ios-ds-components 리뷰 (단위 2) | kept, 시뮬레이터 QA |
| 2026-11-13 | 다른 세션이 폴더 없이 낸 PR(#335, #337~#340)에 Linear 이슈와 `Linear:` 줄이 없었다. #339 제목은 모듈이 없고(`feat: QA10 …`) #338 제목은 ID가 없었다. 폴더 없는 PR의 Linear 규칙이 없었다 | 사람 지적 (2026-11-13) | 이슈 SEO-62~64를 만들어 이었다. 규칙 한 줄 → `work/README.md` "Linear" |
| 2026-11-13 | 머지된 테스트에 정책 값을 고정하려고 `@TestPropertySource`를 더했더니 컨텍스트가 하나 늘어 CI에서 다른 테스트가 DB 연결을 못 얻었다(#344 첫 실행). testing.md Known pitfalls에 있던 함정인데 처음에 연결 풀 줄을 빠뜨렸다 | `/build` 2026-11-13-action-cost-guard 먼저 머지 PR | 같은 속성 묶음에 hikari 풀 줄을 더해 통과. 스위치 테스트도 같은 모양으로 썼다 |
| 2026-11-13 | 테스트의 가짜 API 키(`voyage-key-WRK11-5150`)를 GitGuardian이 진짜 비밀로 봐서 PR 검사가 빨강이 됐다. 값을 바꿔도 PR의 옛 커밋을 다시 보아 계속 빨강이다 | `/build` 2026-11-13-worker-embed-optional (#347) | `fake-voyage-key-on`으로 준비 고침, 경고는 사람이 대시보드에서 닫음 |
| 2026-11-13 | 응답 record에 필수 칸(`/app-config` `agreements.aiProcessingVersion`)을 더해 openapi `required`가 늘자, 머지된 IOS-12 V4가 생성 클라이언트로 옛 본문을 읽다 디코딩에서 깨졌다. spec은 "앱은 자체 Decodable로 읽어 괜찮다"고 적어 이 테스트를 놓쳤다. 2026-11-09 줄과 같은 종류 | `/build` 2026-11-13-user-ai-consent 단위 2 전체 테스트 | 단위 1에서 그 칸을 `@JsonInclude(NON_NULL)` + `@Nullable`로 필수가 아니게 두었다 |
| 2026-11-13 | spec "고칠 머지된 테스트"가 화면 모델에 새로 생길 속성(`termsAgreed` 등)을 써야 고쳐지는 iOS 테스트였다. main에서 컴파일되지 않아 먼저 머지할 폴더 없는 PR로 못 고쳤다 | `/slice` 2026-11-13-user-ai-consent | 스택 단위 3의 테스트 커밋에서 준비 줄만 더했다(판정 줄 그대로, 줄 더하기만) |
| 2026-11-14 | 처리방침(문서)이 "사진은 AI로 보내지 않음"이라고 했는데 실험용 분석기 하나가 사진을 보냈다. 글과 코드가 어긋나도 테스트는 기본값만 보고, 환경 변수로 켜는 경로는 아무것도 막지 않았다 | `/build` 2026-11-14-user-privacy-pages 리뷰 ② (단위 2) | `worker/CLAUDE.md` 규칙 한 줄, 코드로 막는 것은 kept |
| 2026-11-14 | spec "고칠 머지된 테스트"(V16)가 새로 생길 메서드(`openAIProcessing`)를 불러야 고쳐져 먼저 낼 PR이 컴파일되지 않았다. 2026-11-13 user-ai-consent에 이어 두 번째다 | `/slice` 2026-11-14-user-privacy-pages | 판정이 반대가 되지 않아 스택 뒤 폴더 없는 PR로 미뤘다 |
| 2026-11-14 | 새 별도 컨텍스트(V11 `batch-size=2`, 풀 3)를 더했더니 전체 실행에서 테스트 DB 연결 상한을 넘어 뒤 테스트 둘이 기동에 실패했다. 2026-11-13 action-cost-guard 줄과 같은 종류다. test-writer가 풀을 줄였지만 쉬는 연결(`minimum-idle`)을 0으로 두지 않았다 | `/build` 2026-11-14-user-account-purge 전체 테스트 | 준비 고침으로 풀 1·쉬는 연결 0 |
| 2026-11-14 | 실패 로그를 "WARN 이상 한 줄"로 보는 Verify가 Hibernate의 SQL 오류 로그(`org.hibernate.orm.jdbc.error`) 두 줄에 걸렸다. 그 로그는 PostgreSQL 오류 본문(행의 값, 사용자 글)을 그대로 남겨 데이터노출 규칙과도 어긋났다 | `/build` 2026-11-14-user-account-purge V8 | 앱 전체에서 그 로그를 껐다(report Read first) |
| 2026-11-14 | 준비 고침에서 test-writer가 테스트 도우미에 `catch (SQLException ignored)`를 더했다. `/ship` 검사 2가 판정을 끄는 줄로 보는 모양이다 | `/build` 2026-11-14-user-account-purge 준비 고침 | 필요 없는 고침이라 되돌렸다 |
| 2026-11-15 | `SKIP LOCKED`가 빈 값을 줄 때 "다른 서버가 잡음"과 "다른 서버가 이미 지움"을 나누지 않아, 끝까지 도는 반복의 `OFFSET`이 밀려 뒤 계정을 놓칠 뻔했다. 리뷰 ①·② 둘 다 짚었다 | `/build` 2026-11-15-user-account-purge-daily 리뷰 | 잠금이 비면 행이 있는지 보고 나눴다 |
| 2026-11-15 | 머지된 테스트의 준비를 고치며 시계를 하루 넘긴 뒤 그 사용자로 `DELETE /me`를 불러 액세스 토큰이 만료돼 401이 났다 | 고칠 머지된 테스트 PR #371 | 시계를 넘기기 전에 API를 부르는 순서로 바꿨다 |
| 2026-11-16 | spec이 기존 칼럼의 `RENAME`·`DROP` 마이그레이션을 정했는데, `/build` "더하는 것만"과 `/ship` 검사 5와 부딪힌다는 것을 `/design`에서 짚지 않았다. `/slice`에서야 드러났다 | `/slice` 2026-11-16-user-agreement-two-checks | 사람이 그대로 가기로 정하고, 층 2에만 두고 `/ship` 검사 5에서 사람이 머지하게 했다 |
| 2026-11-16 | 테스트 작성자가 서버 테스트를 돌리는 동안 전체 `./gradlew test`를 함께 돌려, 결과 파일이 지워져 `NoSuchFileException`(`in-progress-results-generic.bin`)으로 실패했다 | `/build` 2026-11-16-user-agreement-two-checks 단위 1 | 하나가 끝난 뒤 다시 돌려 통과 |
| 2026-11-16 | 응답에 필수 칸(`agreedAt`)이 생기자 머지된 `AgreementAPITests`의 가짜 200 본문을 생성 클라이언트가 읽지 못했다. 먼저 머지한 "고칠 머지된 테스트" PR(#380)이 놓쳤다. 2026-11-13 user-ai-consent 줄과 같은 종류 | `/build` 2026-11-16-user-agreement-two-checks 단위 3 전체 테스트 | 준비 고침으로 가짜 본문에 `agreedAt`을 더했다 |
| 2026-11-16 | Verify가 `meMe()`로 `agreements`를 읽는다고 썼는데, 생성 `MeResponse`는 `anyOf` 칸을 버려 그 칸이 없다(`RawJSON.swift`). 쓸 수 없는 입구였다 | `/build` 2026-11-16-user-agreement-two-checks V18 | 생성 타입을 직접 디코딩하는 것으로 해석(report Assumptions) |
| 2026-11-16 | 문서의 문장 수를 세는 Verify(`"거부하면 앱을 쓸 수 없습니다" 1번`)가 같은 끝말을 가진 기존 줄(Cloudflare, SEO-92)과 겹쳐 글자 그대로면 2번이었다 | `/build` 2026-11-16-user-agreement-two-checks V19 | 고친 문장 전체로 세는 것으로 해석(report Assumptions) |
| 2026-11-16 | 시뮬레이터 도구의 탭이 늦게 들어가 다음 화면의 다른 줄을 눌렀다. 두 줄이 함께 켜진 것처럼 보여 앱 버그로 착각할 뻔했다 | QA13 시뮬레이터 | 한 번 누르고 2초 기다린 뒤 찍어 다시 확인 |
| 2026-11-13 | 곁가지 기능(임베딩)의 외부 키를 필수 설정으로 두어, 키가 없으면 워커 전체(사진 분석)가 시작하지 않았다. 출시 비용 점검에서 사람과 찾았다 | `/build` 2026-11-13-worker-embed-optional | 키를 선택으로 바꾸고 그 작업 종류만 가져가지 않게 함 |
