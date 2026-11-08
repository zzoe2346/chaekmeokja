# Plan: iOS 기반 결정과 빈 앱 뼈대

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `ios/`에는 `CLAUDE.md`만 있다. 하네스와 `ios-ci.yml`은 #148로 main에 있다.
- 채점 파일 `ios/.swift-format`, `ios/Chaekmeokja.xctestplan`은 스택이 만들 수 없다(검사 3). 폴더 없는 PR로 둔다. 먼저 머지: #149

## Shape

- `ios/Chaekmeokja.xcodeproj`: objectVersion 77, 동기화 폴더 `Chaekmeokja/`·`ChaekmeokjaTests/`, 로컬 패키지 참조 둘(`XCLocalSwiftPackageReference`)
- 타깃 ID 고정: 앱 `CA0000000000000000000001`, 앱 테스트 `CA0000000000000000000002`(#149의 테스트 계획이 이 값을 가리킨다)
- 패키지 폴더를 프로젝트 파일 목록(`Packages` 그룹)에도 넣는다. 빼면 테스트 계획이 패키지 테스트를 소리 없이 건너뛴다(시제품에서 확인)
- 앱 테스트는 앱을 호스트로 돈다(`TEST_HOST`). `Bundle.main`이 앱 번들이다
- `RootModel`(`@MainActor @Observable`, `title`), `RootView`, `DesignSystem.moduleName`, `APIClient.moduleName`

## Verify

- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`xcodebuild test ... -testPlan Chaekmeokja`)
- 결과 묶음에 스위트 `DesignSystemTests`·`APIClientTests`가 있는지: `xcrun xcresulttool get test-results tests --path build/test.xcresult`

## Units

### 1. 빈 앱과 두 패키지가 시뮬레이터에서 빌드·테스트된다
- Branch: app-skeleton
- Depends on: none
- Done when: intent Done when 1~3번째 줄(결정 문서, 앱 타깃·패키지·테스트 타깃, 명령 통과)
- Tests: V1, V2, V3, V4, V5, V6, V7
- Touches: ios 앱 타깃·앱 테스트 타깃·로컬 패키지 둘, `ios/CLAUDE.md`, `docs/dev/decisions/`(ADR 0027~0031), `docs/open-questions.md`
- Risk: none
- Size: M

## App-only

- 빈 앱이 시뮬레이터에서 뜨고 제목 "책먹자"가 보인다(UI 테스트 없음)
- 포맷 규칙을 어긴 파일이 있으면 포맷 검사가 실패한다(`ios-ci` 첫 실행에서 한 번 본다)

## Rejected

- 단위를 앱·패키지로 둘로 나누기: 테스트 계획(#149)이 처음부터 패키지 테스트를 가리켜, 패키지 없는 층은 테스트 계획이 맞지 않는다
- 결정 문서만 따로 한 층: 테스트가 없는 층이 된다. 같은 층의 구현 커밋에 넣는다

## Deferred

- spec Deferred 그대로(필수 검사 설정, 서명·실기기, 공유 상태와 업로드 큐)
- `Features/` 빈 폴더: git이 빈 폴더를 담지 않는다. 첫 화면 폴더(SEO-27)가 만든다
