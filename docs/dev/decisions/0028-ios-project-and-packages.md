# 0028. iOS 프로젝트는 기본 .xcodeproj와 동기화 폴더, 로컬 패키지 둘로 나눈다

- 상태: 채택
- 날짜: 2026-11-08

## 맥락

- Xcode 프로젝트 파일(`project.pbxproj`)은 파일을 더할 때마다 바뀌어 병합 충돌이 잦았다(닫은 초안 #21의 0021이 걱정한 것).
- 코드를 어디서 나눌지(디자인 시스템, API 클라이언트, 화면) 정해야 한다.

## 결정

- **프로젝트**: Xcode 기본 `ios/Chaekmeokja.xcodeproj`. 앱·테스트 폴더는 동기화 폴더(`PBXFileSystemSynchronizedRootGroup`)로 둔다. 파일을 더해도 `project.pbxproj`가 거의 바뀌지 않는다.
- **패키지**: 로컬 Swift 패키지 `ios/Packages/DesignSystem`(토큰, 컴포넌트)과 `ios/Packages/APIClient`(생성된 클라이언트, 에러 코드, 토큰 갱신) 둘. 화면은 앱 타깃 `Chaekmeokja/Features/`에 둔다.
- 원격 Swift 패키지는 로컬 패키지의 `Package.swift`에만 둔다. 앱 프로젝트에 직접 붙이지 않는다(`Package.swift`를 고치면 `pr-check`가 block).
- 패키지 폴더는 프로젝트 파일 목록에도 넣는다. 그래야 테스트 계획이 패키지 테스트를 찾는다.

## 근거

| 후보 | 장점 | 단점 |
| --- | --- | --- |
| **기본 .xcodeproj + 동기화 폴더** (고름) | 새 도구가 없다. Xcode 16부터 파일 추가가 프로젝트 파일을 거의 바꾸지 않는다 | 타깃·설정을 바꾸면 여전히 `project.pbxproj`를 고친다 |
| XcodeGen | 프로젝트를 YAML에서 만든다. 충돌이 없다 | 도구가 하나 더 생기고 이 Mac에 없다. 생성 단계를 잊으면 빌드가 어긋난다 |
| Tuist | 모듈화와 캐시까지 해 준다 | 배울 것이 많고, 앱 하나에는 크다 |

- 패키지를 둘로만 나누는 것은 경계가 분명한 곳(화면과 무관한 디자인, 서버와의 계약)만 먼저 떼기 위해서다.

## 대가와 재검토 조건

- 앱 타깃이 커져 빌드가 느려지거나 화면끼리 엉키면 `Features/`를 패키지로 더 나눈다.
- 동기화 폴더에서도 프로젝트 파일 충돌이 잦으면 XcodeGen을 다시 본다.
