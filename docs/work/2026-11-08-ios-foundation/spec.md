# Spec: iOS 기반 결정과 빈 앱 뼈대

intent: [intent.md](intent.md) · previous: none
depends: none
roadmap: none
linear: SEO-24
screens: none (시안 없음)

이 폴더가 iOS 기반 결정의 기준 문서다. 기능 ID는 새 영역 `IOS`(앱 기반)를 쓴다. 이 폴더의 `/slice`보다 먼저 아래 "하네스" 절의 도구 PR이 머지되어야 한다. 그 전에는 `queue_status.py`가 이 폴더를 `skipped`로 보므로 `/queue`가 꺼내지 않는다.

## Design

### 폴더 구조

```
ios/
├── CLAUDE.md
├── .swift-format                 포맷 규칙 (채점 파일)
├── Chaekmeokja.xcodeproj         앱 타깃, 앱 테스트 타깃, 스킴 하나
├── Chaekmeokja.xctestplan        앱 테스트와 패키지 테스트를 함께 돌리는 계획 (채점 파일)
├── Chaekmeokja/                  앱 타깃 (동기화 폴더)
│   ├── App/                      진입점(@main), 루트 화면
│   ├── Features/                 화면별 폴더. 이번에는 비어 있다
│   └── Resources/                AccentColor, 에셋
├── ChaekmeokjaTests/             앱 테스트 타깃 (동기화 폴더)
└── Packages/
    ├── DesignSystem/             Package.swift, Sources/DesignSystem, Tests/DesignSystemTests
    └── APIClient/                Package.swift, Sources/APIClient, Tests/APIClientTests
```

- 앱 이름과 번들 ID: `Chaekmeokja`, `com.chaekmeokja.app`. 화면에 보이는 이름은 "책먹자".
- 최소 iOS 26.0. 앱 타깃과 두 패키지(`platforms: [.iOS(.v26)]`)가 같다.
- 루트 화면은 빈 `NavigationStack`과 제목 하나다. 제목은 `@Observable` 화면 모델 `RootModel.title`("책먹자")에서 읽는다. 화면 모델 모양(ADR 0029)을 처음 보이는 자리다. 탭과 화면은 SEO-27에서 만든다.
- 두 패키지는 이번에 공개 타입 하나씩만 둔다(`DesignSystem.moduleName`, `APIClient.moduleName` 같은 상수). 앱 타깃이 두 패키지를 링크하는지 테스트로 보기 위해서다.
- 원격 Swift 패키지는 앱 타깃에 직접 붙이지 않는다. 로컬 패키지의 `Package.swift`에만 둔다. 그래야 의존성이 `Package.swift` 한 종류의 파일에만 있어 하네스가 검사할 수 있다.

### 명령

`ios/`에서 돈다. `ios/CLAUDE.md` "명령"에 그대로 적는다.

| 무엇 | 명령 |
| --- | --- |
| 빌드 | `xcodebuild build -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17'` |
| 테스트 | `xcodebuild test -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -testPlan Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17' -resultBundlePath build/test.xcresult` |
| 포맷 검사 | `swift format lint --strict --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages` |
| 포맷 고치기 | `swift format --in-place --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages` |

- `build/`는 `.gitignore`에 넣는다.
- 시뮬레이터 이름 `iPhone 17`은 이 Mac에 있는 기기다. 바꾸면 `ios/CLAUDE.md`와 `ios-ci.yml`을 같이 고친다.

### 테스트 이름

- Swift Testing만 쓴다. XCTest는 UI 테스트가 필요해질 때 다시 본다.
- 테스트 파일 하나에 `@Suite` 구조체 하나를 두고, 구조체 이름은 파일 이름과 같다(`RootModelTests.swift` → `struct RootModelTests`). 하네스가 바뀐 파일에서 스위트 이름을 이것으로 얻는다.
- 이름은 서버의 `@DisplayName`처럼 `@Test("<기능 ID> V<번호> <설명>")`. 예: `@Test("IOS-01 V1 앱 최소 iOS는 26.0이다")`.

### ios-ci

`.github/`와 `scripts/`는 `/ship` 검사 3이 막으므로, 이 절도 아래 "하네스"의 도구 PR이 만든다. 이 폴더의 PR은 그 `ios-ci`로 검사받는다. 깨끗한 뼈대에서 포맷 검사가 통과하는 것은 `ios-ci`가 초록인 것(검사 1)으로 본다.

- 새 워크플로 `.github/workflows/ios-ci.yml`. `server-ci.yml`과 같은 모양으로, 워크플로 단위 `paths` 필터 없이 `changes` 잡이 `ios/` 변경을 보고 `ios-test` 잡을 `if`로 건너뛴다.
- `changes`는 `RUNNER_LABELS` 변수를 따른다. `ios-test`는 늘 `["self-hosted","macOS"]`에서 돈다. GitHub macOS 러너는 쓰지 않는다.
- `ios-test`가 하는 일: 포맷 검사 → 테스트 명령 → 결과 묶음을 JUnit XML로 바꿔 아티팩트 `ios-junit`으로 올린다.
- 바꾸기: `xcrun xcresulttool get test-results tests --path build/test.xcresult`의 JSON을 `scripts/xcresult_junit.py`가 `TEST-ios.xml`로 바꾼다. `classname`은 스위트 이름, `name`은 테스트 표시 이름이다. 실패·건너뜀은 JUnit과 같은 뜻으로 옮긴다.

### 하네스

이 절은 이 폴더의 `/slice`보다 먼저 올리는 **폴더 없는 도구 PR**의 계약이다(`chore(tooling): 하네스가 ios 작업 폴더를 다루기`). 그 PR은 사람이 "머지해"로 승인한다. 이 폴더의 `/build`는 이 절을 구현하지 않는다.

| 곳 | 바꾸는 것 |
| --- | --- |
| `queue_status.py` | `ios`를 `skipped`에서 뺀다. `worker`만 남긴다 |
| `ship_check.py` 허용 목록(검사 3) | `ios/`를 허용한다. 채점 파일에 `ios/.swift-format`, `ios/Chaekmeokja.xctestplan`을 더한다. `ios/CLAUDE.md`는 다른 `CLAUDE.md`처럼 NOTE |
| `ship_check.py` 의존성(검사 3) | `ios/**/Package.swift`에 더한 `.package(` 줄은 spec `Dependencies:`에 적힌 것만 허용한다. `.xcodeproj`의 `XCRemoteSwiftPackageReference`는 늘 막는다 |
| `ship_check.py` 테스트 커밋(검사 2) | 판정 줄에 Swift 모양을 더한다: `#expect`, `#require`, `@Test`, `@Suite`. 판정을 끄는 줄: `.disabled`, `.enabled(if:`, `withKnownIssue`, `return` 한 줄 |
| `ship_check.py` Verify(검사 V) | `ios/**/*Tests.swift`의 바뀐 파일 이름을 스위트 이름으로 본다. `ios-ci.yml`의 `ios-junit` 아티팩트를 서버 JUnit과 같이 읽는다. 소스만 볼 때는 더한 `@Test("…")` 문자열에서 찾는다 |
| `test_names.py` | `@Test("…")`에서 이름을 읽는다(`display_name`처럼) |
| `red_check.py` | 테스트 커밋에 `ios/` 테스트가 있으면 이 Mac에서 위 "테스트" 명령을 돌린다. 빌드가 안 되는 것도 실패로 친다 |
| `/ship`·`/build`·`/slice` 스킬, `docs/dev/testing.md` "Worker and iOS", `docs/work/README.md` | ios는 서버처럼 간다고 적는다. 기능 ID 목록에 `IOS`를 더한다 |
| `.github/workflows/ios-ci.yml`, `scripts/xcresult_junit.py` | 위 "ios-ci" 절 |
| `test_scripts.py` | 아래 시험을 더한다 |

도구 PR이 `test_scripts.py`로 확인할 것(이 폴더의 Verify가 아니다. `/ship` 검사 V는 이 스택이 바꾼 테스트만 본다):

- `test_names.py`: `@Test("IOS-01 V1 설명")` → `IOS-01`, V1 / `@Test("설명만")` → 없음
- 검사 3: `ios/Packages/X/Package.swift`에 Dependencies에 없는 `.package(` 줄 → FAIL / 적힌 줄 → 통과. `project.pbxproj`의 `XCRemoteSwiftPackageReference` → 늘 FAIL. `ios/.swift-format` 변경 → FAIL
- 검사 2: 테스트 커밋 뒤 있던 Swift 테스트에 `.disabled`·`.enabled(if:`·`withKnownIssue` 더함 → FAIL / 새 `@Test` 파일 더함 → 통과
- 검사 V: 바뀐 `FooTests.swift`의 스위트 `FooTests`에서 `IOS-01 V1` 통과 → PASS / 다른 스위트에만 있으면 FAIL
- `queue_status.py`: ios 폴더 → `skipped` 아님 / worker 폴더 → `skipped`
- `xcresult_junit.py`: 통과 1·실패 1·건너뜀 1 샘플 JSON → `tests=3`, `failures=1`, `skipped=1`, `classname`은 스위트 이름
- `ios-ci.yml` `changes`: `ios/`만 바뀐 diff → `ios=true` / `docs/`만 → `ios=false` (`changes`의 셸 조각을 시험한다)

## Decisions

- 최소 iOS 26.0. 디자인 시스템의 Liquid Glass(`.glassEffect`, `.glassProminent`, `GlassEffectContainer`)를 `if #available` 분기 없이 쓴다. 대안 iOS 18은 기기가 더 많지만 사용자가 아직 없어 코드 단순함이 먼저다. 옛 초안 ADR 0019와 같다. ADR 0027로 남긴다
- 프로젝트: Xcode 기본 `.xcodeproj`, 폴더는 Xcode 16부터 있는 동기화 폴더(`PBXFileSystemSynchronizedRootGroup`). 파일을 더해도 `project.pbxproj`가 거의 바뀌지 않아 병합 충돌이 적다. 대안 XcodeGen·Tuist는 새 도구가 하나 더 생기고 이 Mac에 없다. 옛 초안 ADR 0021의 걱정(병합 충돌)을 동기화 폴더가 줄인다. ADR 0028로 남긴다
- 패키지: 로컬 Swift 패키지 `DesignSystem`(토큰, 컴포넌트)과 `APIClient`(생성된 클라이언트, 에러 코드, 토큰 갱신) 둘. 화면은 앱 타깃 `Features/`에. 패키지를 더 나누는 것은 앱 타깃이 커졌을 때 본다. ADR 0028에 같이 적는다
- 상태 관리: 화면마다 `@Observable` 화면 모델, 구조 라이브러리(TCA 등) 없음. 화면 모델은 `APIClient`를 프로토콜로 받아 가짜 구현으로 미리 보기와 테스트를 한다. 대안 TCA는 코드 모양을 바꾸고 배울 것이 많다. 옛 초안 ADR 0020과 같다. ADR 0029로 남긴다
- API 클라이언트: 서버가 내보낸 OpenAPI로 `swift-openapi-generator` 빌드 플러그인이 `APIClient` 패키지 안에서 만든다(런타임 `swift-openapi-runtime`, 전송 `swift-openapi-urlsession`). 이번에는 정하기만 하고, 패키지를 붙이는 것은 SEO-15 뒤의 폴더다. 대안 손으로 쓰기(옛 초안 ADR 0022)는 서버와 어긋나도 실행해 봐야 안다. ADR 0030으로 남기고, 옛 0022의 결정을 뒤집었다고 적는다
- 포맷·린트: `swift-format`(Xcode 툴체인에 들어 있음), `--strict`로 경고도 실패. 설정은 `ios/.swift-format` 하나. 대안 SwiftLint·SwiftFormat(nicklockwood)은 따로 설치해야 한다. `ios/CLAUDE.md`에 적는다(ADR 없음, 비교가 가볍다)
- 테스트: Swift Testing, 시뮬레이터에서 `xcodebuild test`와 테스트 계획 하나. 패키지 테스트도 그 계획으로 같이 돈다(`swift test`는 iOS 전용 패키지에서 macOS로 돌아 쓰지 않는다)
- iOS CI: 개발 Mac 셀프 호스티드 러너의 `ios-ci`. ios 작업 폴더도 `/queue` → `/ship`으로 자동 머지한다. 2026-11-05의 "로컬 Xcode만, 사람이 머지"를 #142 이후 바꾼 것이다. SEO-25를 이 폴더가 흡수한다. ADR 0031로 남긴다
- 하네스 변경은 폴더 없는 도구 PR로 먼저(`docs/work/README.md` "폴더 없이 하는 것"). 이 폴더의 `/ship`이 그 하네스로 검사받는다
- ADR 번호는 0027부터. 0019~0022는 닫은 #21이 썼으므로 다시 쓰지 않는다(`decisions/README.md` "번호는 다시 쓰지 않습니다")
- 기능 ID 영역 `IOS`(앱 기반). 화면 기능은 그 기능의 ID(LIB, SES 등)를 쓰고, 어느 기능에도 속하지 않는 앱 기반만 `IOS`
- `roadmap: none`. 로드맵 iOS 절에는 번호 표가 없다. `queue_status.py`는 999로 보고 서버 폴더 뒤에 꺼낸다
- `open-questions.md` "개발"의 "iOS 프로젝트" 줄을 지운다. `ios/CLAUDE.md` "아직 정하지 않은 것"은 "화면끼리 공유하는 상태(로그인, 업로드 큐)를 어디에 둘지"와 "업로드 큐 설계"만 남긴다
- Dependencies: none (이번에는 원격 패키지를 붙이지 않는다. OpenAPI 생성 패키지는 다음 폴더의 Dependencies에 적는다)

<!-- 읽음: ios/CLAUDE.md, docs/common/screens.md "시안", docs/design/README.md, design-system.md (Liquid Glass 전제), open-questions.md "개발", docs/dev/git.md "CI 러너", testing.md, scripts/queue_status.py·ship_check.py·test_names.py·red_check.py, .claude/skills/ship, origin/docs/ios-decisions의 ADR 0019~0022와 ios-plan.md (옛 초안), docs/dev/risk.md (위험 라운드), decisions/README.md (번호 규칙), server-ci.yml (같은 모양) -->

## Verify

- V1 (IOS-01) 앱 번들의 `MinimumOSVersion` → `"26.0"`
- V2 (IOS-01) 앱 테스트 타깃에서 `DesignSystem.moduleName` → `"DesignSystem"` (앱이 패키지를 링크한다)
- V3 (IOS-01) 앱 테스트 타깃에서 `APIClient.moduleName` → `"APIClient"`
- V4 (IOS-01) 스위트 `DesignSystemTests`(패키지 테스트 타깃)의 `IOS-01 V4` 테스트가 앱 테스트 계획 결과에 나오고 통과 (계획에서 패키지를 빼면 이 테스트가 결과에 없어 검사 V가 실패한다)
- V5 (IOS-01) 스위트 `APIClientTests`의 `IOS-01 V5` 테스트가 앱 테스트 계획 결과에 나오고 통과 (V4와 같은 대조)
- V6 (IOS-01) 앱 번들의 `CFBundleIdentifier` → `"com.chaekmeokja.app"`, `CFBundleDisplayName` → `"책먹자"`
- V7 (IOS-01) `RootModel().title` → `"책먹자"`

## Deferred

- 저장소 보호 규칙의 필수 검사에 `ios-ci`의 `changes`·`ios-test`를 더하는 것. GitHub 설정이라 사람이 한다. 도구 PR 본문에 적는다
- 포맷 검사가 규칙을 어긴 파일에서 실패하는지는 테스트로 확인할 수 없다. `ios-ci`가 처음 돌 때 일부러 어긴 커밋으로 한 번 본다(plan App-only)
- verify-reviewer가 하네스·ios-ci 시나리오를 Verify로 더하자고 했다. 받아들이지 않았다: 그 코드는 `.github/`·`scripts/`라 이 스택이 바꿀 수 없고, 검사 V는 Swift·Java 테스트 이름만 본다. 대신 "하네스" 절에 도구 PR이 `test_scripts.py`로 확인할 것으로 옮겼다
- 결정 문서(ADR 0027~0031, `ios/CLAUDE.md` "정한 것", `open-questions.md`의 줄 지우기)는 Verify로 테스트하지 않는다. 링크는 `check_docs.py`가 보고, 내용은 몰아 보기에서 본다
- 빈 앱이 시뮬레이터에서 뜨는지(루트 화면 "책먹자")는 UI 테스트 없이 plan App-only로 본다. UI 테스트(XCUITest)는 화면이 생긴 뒤 다시 본다
- Mac이 꺼지거나 잠들면 `ios-ci`가 기다린다. `/ship`의 CI 기다림이 길어지면 그때 본다
- 서명과 실기기 배포, Apple 개발자 계정(유료)은 TestFlight 전에 따로 정한다
- 화면끼리 공유하는 상태(로그인, 업로드 큐)를 어디에 둘지, 업로드 큐 설계는 그 화면을 만들 때 정한다
