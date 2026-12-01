---
paths:
  - "ios/ChaekmeokjaTests/**"
  - "ios/Packages/*/Tests/**"
---

# iOS 테스트를 다룰 때

공통 규칙은 `tests.md`. 명령은 `ios.md` "명령".

- 테스트 파일 하나에 `@Suite` 구조체 하나, 이름은 파일 이름과 같다(`LibraryModelTests.swift` → `struct LibraryModelTests`).
- 판정 줄: `#expect`, `#require`, `@Test`, `@Suite`, 기대값 리터럴, 기대값 표의 `Row(…)` 줄. 있던 테스트 파일에 판정을 끄는 줄(`.disabled`, `.enabled(if:`, `withKnownIssue`, 값 없는 `return` 한 줄)을 더하지 않는다.

## Known pitfalls

- **테스트도 `swift format lint --strict`를 지난다**: 긴 `@Test` 이름이 줄 길이에 걸린다. 테스트 커밋 전에 돌린다. 커밋 뒤에는 그 줄을 고칠 수 없다.
- **`@Test` 이름은 256자 이하**: xcresult가 이름을 256자까지만 남겨, 더 길면 `pr-check`가 Verification 표의 이름을 CI 결과에서 찾지 못하고("CI에서 실행되지 않았다") `red_check`는 "판정 못 함"을 낸다(SEO-178). 여러 줄로 나눠 lint를 지나도 이름 길이는 그대로다. 테스트 커밋 전에 센다.
- **기기 저장소를 테스트끼리 같이 쓰지 않는다**: `UserDefaults.standard`에 남긴 값은 다음 실행까지 남는다. 값을 보는 테스트는 따로 만든 `UserDefaults(suiteName:)`를 쓴다.
- **시뮬레이터·패키지에서 다르게 도는 API**: `FileManager.attributesOfItem`은 파일 보호(`.protectionKey`)를 비워 주니 `URLResourceValues.fileProtection`으로 읽는다. SwiftPM 패키지 테스트는 호스트 앱이 없어 키체인이 `-34018`을 내니 키체인 테스트는 `ChaekmeokjaTests`에 둔다. `ios/Config/Info.plist`는 전처리 줄(`#if`)이 있어 그대로 파싱하면 실패한다.
- **생성 클라이언트는 `anyOf: [$ref, null]` 칸을 버린다**: swift-openapi-generator가 오류 없이 빼, 생성 타입으로 그 칸을 읽을 수 없다. `RawJSON.getJSON`으로 읽는다.
- **움직임을 코드 글자로 고정하지 않는다**: 지난 테스트가 곡선(`Animation.smooth(duration: 0.4)`)을 글자로 세어, 움직임을 한 곳(`DSMotion`)으로 모으는 일을 막았다(ADR 0039). 곡선은 `MotionSourceTests`에 맡기고, 판정은 "무엇이 보이고 언제 바뀌나"를 화면 모델로 본다.
- **"몇 초 안에 참이 되기"를 기다리지 않는다**: 전체 실행에서는 테스트가 함께 돌아 협력 스레드 풀과 디스크가 붐빈다. 혼자 0.1초인 테스트가 7~10초 걸려 2초 한도의 기다림이 깨졌다(CAP-01 V20, MY-02 V12). 기다릴 일이 일어났다는 것을 가짜가 continuation으로 알리게 하고 그것을 기다린다(`UploadGate.arrival()`, `KeyedHighlightListAPI.arrival(query:)`). 오지 않으면 끝나지 않으니 그 테스트에 `.timeLimit(.minutes(1))`을 둔다.
