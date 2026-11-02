# 0021. iOS는 Xcode 기본 프로젝트 + 로컬 Swift 패키지 2개

- 상태: 채택
- 날짜: 2026-11-02

## 맥락

Xcode 프로젝트를 어떻게 관리하고 코드를 어떻게 나눌지 정해야 했다(`open-questions.md` "iOS 프로젝트").

## 결정

- 프로젝트는 Xcode 기본 `.xcodeproj`로 관리한다. XcodeGen·Tuist는 쓰지 않는다.
- 앱 타깃 밖에 로컬 Swift 패키지 두 개를 둔다. `DesignSystem`(토큰, 컴포넌트 7종)과 `APIClient`(요청·응답 DTO, 에러 코드, 토큰 갱신).
- 폴더 구조는 [`../ios-plan.md`](../ios-plan.md) "폴더 구조".

## 근거

- 새 도구를 줄인다. Xcode만 알면 된다.
- `DesignSystem`을 떼면 화면이 토큰과 컴포넌트만 쓰게 되고, 앱을 띄우지 않고도 미리 보기와 테스트를 돌릴 수 있다. `APIClient`를 떼면 DTO가 `dev/api/`와 1:1로 한곳에 모인다.
- 대안 XcodeGen·Tuist는 `.xcodeproj`를 파일에서 만들어 병합 충돌이 없지만, 도구 하나를 더 배워야 한다.

## 대가와 재검토 조건

- `.xcodeproj`는 병합 충돌이 나기 쉽다. 브랜치 여러 개에서 iOS를 동시에 고치다 충돌이 잦으면 XcodeGen을 다시 본다.
