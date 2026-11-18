# Plan: 서재 이어서 하기 칩을 할 일 문구로

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- 칩 문구는 `LibraryModel.chipText(for:)` 한 곳(`review` → "N장 남음", `action` → "제안 N개"). `LibraryView.pendingRow`가 `StatusChip`으로 그리고, 큰 글자에서는 칩이 제목 아래로 내려간다(QA3-02). 앞 폴더 LIB-08(#442~#444)은 머지됨.
- 예시 문구 "1장 남음"이 `ComponentGallery`, `design-system.md` 두 곳(193, 316행)에 있다.
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/LibraryModelTests.swift` "LIB-01 V20" (폴더 없는 PR, /build가 연다)

## Shape

- `LibraryModel.chipText(for:)`: `review`에서 `remainingPhotoCount ?? 0`이 1 이상이면 "N장 보기", 0이면 "마치기만 남음". 이름과 모양은 그대로.
- 새 타입·API 없음.

## Verify

- 단위별: `xcodebuild test … -only-testing:ChaekmeokjaTests/LibraryModelTests` (`ios/CLAUDE.md` 명령 절)
- 전체: `ios/CLAUDE.md` 포맷 검사와 테스트 명령

## Units

### 1. 이어서 하기 칩이 남은 일을 말한다
- Branch: pending-chip-copy
- Depends on: none
- Done when: LIB-09
- Tests: V1, V2, V3, V4, V5, V6
- Touches: iOS Library 화면 모델, DesignSystem 갤러리 예시, docs(design-system, screens)
- Risk: none
- Size: S

## App-only

- 큰 글자(AX)에서 "마치기만 남음" 칩이 한 줄로 끝나는지 시뮬레이터로 본다 (intent Done when 주석)

## Rejected

- 문구와 문서를 두 단위로 나누기: V5가 코드와 문서를 함께 세어 한 단위에서 처음 통과한다

## Deferred

none
