# Plan: 화면 문구 정리

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- 문구는 화면 뷰와 모델에 글자로 박혀 있다. `SentenceCard`의 "전체 보기"만 `DesignSystem` 패키지 안이다. spec 표의 줄 번호는 `55617e5` 기준이고, `2026-11-13-ios-edit-flow` 머지(`4747298`) 뒤 몇 줄씩 밀렸다(문구 자리는 같음).
- 먼저 머지: 고칠 머지된 테스트 `ActionListTests`·`ActionDeleteUndoTests`·`ActionDetailTests`·`LibraryCoverTests`·`BookEditTests`·`BookDetailTests`·`HighlightPageDeleteTests`·`CaptureConfirmCardTests`·`CaptureOriginalViewerTests`·`AccountDeleteTests`·`SettingsLogoutTests`·`SentenceCardTests`·`ComponentGallerySampleTests` (#317, 옛·새 문구 둘 다 받게 함)

## Shape
- 새 타입·메서드 없음. 문자열만 바꾼다.
- 소스 읽기 테스트는 `TabBarKeptTests`처럼 `ios/Chaekmeokja`와 `ios/Packages/DesignSystem/Sources`의 `.swift`를 읽고, 주석 줄(앞 공백 뒤 `//`)을 뺀다.

## Verify
- 전체: `ios/CLAUDE.md` 테스트 명령(테스트 계획 `Chaekmeokja`)과 포맷 검사
- 단위별: 같은 명령에 `-only-testing:ChaekmeokjaTests/<스위트>`

## Units

### 1. 지우기와 같은 뜻 같은 말
- Branch: same-words
- Depends on: none
- Done when: SET-05, MY-09 (지우기), ACT-02, IOS-04, SES-01, LIB-04, MY-07
- Tests: V1, V2, V3, V9, V10, V11, V12
- Touches: iOS 앱 Settings·AccountDelete·Actions·ActionSuggest·BookPicker·BookDetail·ActionDetail 화면과 모델, DesignSystem 패키지 SentenceCard·Gallery
- Risk: none
- Size: S

### 2. 개수 단위와 알림 한 줄
- Branch: counts-and-lines
- Depends on: 1
- Done when: MY-06, IOS-20, REV-14, LIB-05 (독서 중 알림), SES-02
- Tests: V4, V5, V6, V7, V8
- Touches: iOS 앱 Actions·Library·Review·BookDetail·Reading 화면과 모델
- Risk: none
- Size: S

### 3. 실패·진행 안내와 마침표
- Branch: tails-and-periods
- Depends on: 2
- Done when: MY-05, CAP-01, CAP-09, REV-08, SET-04, SET-05, LIB-05, ACT-04, MY-09, REV-10, AUTH-04, IOS-17 (마침표)
- Tests: V13, V14, V15, V16, V17, V18, V20
- Touches: iOS 앱 HighlightDetail·Capture·Review·Settings·AccountDelete·BookDetail·ActionSuggest·ActionDetail·Agreement·Launch 화면과 모델
- Risk: none
- Size: M

### 4. 말투 규칙과 화면 문서
- Branch: copy-docs
- Depends on: 3
- Done when: (문서)
- Tests: V19
- Touches: `docs/design/design-system.md`, `docs/common/screens.md`
- Risk: none
- Size: S

## App-only
- 바뀐 문구가 화면에서 잘리지 않고 보이는지(서재 표지 "문장 N개", 해보기 목록 머리, 되짚어 보기 버튼): 시뮬레이터 QA

## Rejected
- 문구를 한 파일(문자열 표)로 모으기: 화면 문구 정리 범위를 넘고 코드 모양이 바뀐다.

## Deferred
- spec Deferred 그대로.
