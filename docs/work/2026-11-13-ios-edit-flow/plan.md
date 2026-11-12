# Plan: 고치기·지우기 흐름 통일과 버그 2개

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- 문장 고치기 시트(`HighlightEditSheet`)는 이미 위 툴바 저장, 바뀐 게 없으면 저장 꺼짐, 버리기 확인을 가졌다. 책 고치기는 아래 dsPrimary 저장, 해보기 상세는 카드 안 제자리 고치기다.
- S08 원본 보기의 쪽수 저장은 `ReviewModel.message`에 오류를 둔다. S13 쪽수는 알림 + 서버 검증이다.
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/BookEditTests.swift` (폴더 없는 PR, /build가 연다)

## Shape
- `HighlightDetailModel`: `editCounterText`, `canSavePage`, `isMenuEnabled`, `isSavingEdit`(private(set))
- `BookDetailModel`: `editTitleCounterText`, `editAuthorCounterText`, `canSaveEdit`에 처음 값 비교
- `ActionDetailModel`: `editCounterText`, `isMenuEnabled`, `canSaveEdit`에 처음 값 비교. 새 뷰 `ActionDetailEditSheet`
- `ReviewModel`: `pageSaveError`, `clearPageSaveError()`
- `BookAddModel.isDirty`, `ActionListModel`의 `isVoiceOverRunning` 주입과 `dismissBanner()`

## Verify
- 전체: `ios/CLAUDE.md` 테스트 명령(테스트 계획 `Chaekmeokja`)과 포맷 검사
- 단위별: 같은 명령에 `-only-testing:ChaekmeokjaTests/<스위트>`

## Units

### 1. 문장·책 고치기 시트가 같은 틀
- Branch: sheet-frame
- Depends on: none
- Done when: MY-05, LIB-05 (고치기 시트 틀)
- Tests: V3, V4
- Touches: iOS 앱 BookDetail·HighlightDetail 화면과 모델
- Risk: none
- Size: S

### 2. 해보기 고치기를 메뉴 → 시트로
- Branch: action-edit-sheet
- Depends on: 1
- Done when: MY-08
- Tests: V1, V2, V5, V6, V7, V8
- Touches: iOS 앱 ActionDetail 화면과 모델
- Risk: none
- Size: M

### 3. 쪽수 고치기와 더 보기 메뉴
- Branch: page-and-menu
- Depends on: 2
- Done when: CAP-06, MY-05 (쪽수 규칙, 메뉴)
- Tests: V9, V10, V11, V12, V13
- Touches: iOS 앱 Review·HighlightDetail·BookDetail 화면과 모델
- Risk: 중복
- Size: M

### 4. 책 추가 버리기 확인, 실행 취소 띠, 오류 색, 문서
- Branch: add-banner-docs
- Depends on: 3
- Done when: LIB-03, MY-09
- Tests: V14, V15, V15b, V16, V17, V18
- Touches: iOS 앱 Library·Actions·MySentences·Review 화면과 모델, docs/common/screens.md, docs/design/design-system.md
- Risk: none
- Size: M

## App-only
- 고치기 시트의 툴바 자리, 글자 수 위치와 경고색, 책 추가 확인 창, 띠의 닫기 버튼과 VoiceOver 읽기: 시뮬레이터 QA

## Rejected
- 해보기 상세 고치기를 시트 대신 제자리에 두고 버리기 확인만 더하기: 사용자가 메뉴 → 시트로 정했다

## Deferred
- spec Deferred와 같다
