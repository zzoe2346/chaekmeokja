# Report: 책 상세 독서 시작, 문장 상세 정리, 고치기 문구, 세션 배경

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

## Assumptions
- slice: 문서 변경(screens.md, design-system.md)과 문서 대조 V17을 단위 3에 모은다 (screens.md를 여러 층이 고치면 rebase가 부딪힌다)
- slice: V17 문서 대조는 앱 테스트가 `#filePath`에서 저장소 루트를 찾아 `docs/`를 읽는다 (iOS 테스트 계획 밖에 문서 검사가 없고, `TabBarKeptTests`가 같은 방법으로 소스를 읽는다)

## Changes
- fix-wording: `ReviewModel`의 주석 "직접 쓴 문장 고치기"도 "직접 쓴 문장을 고친다"로 바꿨다(화면 문구 아님, 옛 문구를 찾을 때 걸리지 않게)
- highlight-menu: `TextDiff.swift`도 지웠다. AI 시트만 쓰던 코드다(spec 지움 목록 밖)
- highlight-menu: 테스트 커밋의 `@Test` 한 줄이 포맷 검사(줄 길이)에 걸려, 푸시 전에 그 커밋을 `swift format`대로 다시 썼다(판정 내용은 그대로)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| fix-wording: `conventions.md`의 `AI_CORRECTION_UNAVAILABLE` 줄에 "직접 고치기"가 남음 | Low | kept | 서버 API 문서라 SEO-57에서 함께 정리한다(spec Deferred) | fix-wording |
| session-background: S05·S08 배경이 실제로 같은 색으로 이어지는지 소스로만 봄. S08은 `NavigationStack` 안 `content`에 붙어 막대 영역은 시스템이 그린다 | Medium | kept | 시험 브랜치에서 사용자가 실기기로 보고 승인한 모양 그대로다. 시뮬레이터 QA로 본다 | session-background |
| session-background: 크로스페이드 동안 옛 화면과 새 화면이 겹침 | Low | kept | 밀기 전환에서도 두 화면이 함께 있었다. 새 위험이 아니다 | session-background |
| book-detail-start: 세션 닫힘 → 다시 부르기 연결은 소스 대조(V16)로만 본다 | Medium | kept | 모델 동작은 V6이 보고, 뷰 연결은 서재와 같은 방법이다. 시뮬레이터 QA로 본다 | book-detail-start |
| book-detail-start: 시작 중 두 번 누름, 시간 초과 뒤 다시 누름 | Low | fixed | `isStarting` 가드(V4), 서버 409 → 그 세션 열기(V3) | book-detail-start |
| book-detail-start: 시작 404에서 서재를 다시 부르지 않음 | Low | kept | 서재는 세션 닫힘·포그라운드에서 다시 부른다. 지운 책이 오래 남지 않는다 | book-detail-start |
| book-detail-start: 다른 세션이 닫혀도 스택의 S15가 다시 부름 | Low | kept | 요청 몇 번이고 화면은 깜빡이지 않는다(`book != nil`이면 `.loading`으로 가지 않음) | book-detail-start |
| highlight-menu: `edit(text:method:)`의 `method`와 `.ai`가 죽은 경로로 남음 | Low | kept | `APIClient` 계약 사본과 함께 SEO-57에서 정리한다 | highlight-menu |
| highlight-menu: 쪽수 고치기·지우기 요청 중에도 "문장 고치기"가 열림 | Low | kept | 이 층이 만든 틈이 아니고, 저장은 `isSavingEdit`가 막는다 | highlight-menu |
| highlight-menu: V9가 따옴표 포함 `"AI로 고치기"`만 셈 | Low | kept | spec V9 글자와 같고, `AIFixSheet`·`startAIFix`도 0번으로 본다 | highlight-menu |
| book-detail-start: `startReading()`이 상태·지우기 오류 문구도 지움 | Low | kept | 앞 오류 문구를 치운다. 고치기·상태 바꾸기도 같은 식이다 | book-detail-start |

## Not tested
- session-background: 배경이 실제로 화면 전체를 채우는지, 이음새 없이 크로스페이드로 보이는지, 수정자의 위치와 순서(V13·V14는 소스 글자만 셈)
- session-background: V14의 대조군(S10·S11 `DSColor.bg`)은 구현 전에도 통과한다(spec "지금도 맞음")
- fix-wording: V12의 수정·편집·변경 검사는 한 줄 안 `"…"` 리터럴만 본다(여러 줄 문자열 밖), V11은 "문장 고치기"가 직접 쓴 문장 시트 제목인지 보지 않는다, V17은 규칙 줄의 내용을 보지 않는다, 버리기 버튼은 개수만 센다
- fix-wording: V11의 `"직접 입력"`, V12의 `"쪽수 고치기"`, V17의 S03 흐름 대조군은 구현 전에도 통과한다(spec "지금도 맞음")
- highlight-menu: 뷰 메뉴 항목의 실제 순서와 `.editText` → `startEdit()` 연결(모델 `menuItems`만 판정), 문장 카드에 문장만 남았는지, `Button("문장 고치기"`가 메뉴 안에 있는지, 시트 제목이 화면에 뜨는지
- book-detail-start: 버튼이 실제로 보이는지, 목록 마지막 줄을 가리지 않는지, 오류 문구 위치(V15는 소스 문자열만 셈)
- book-detail-start: `.onChange(presentedSession == nil)` 조건이 뜻대로 도는지(V16은 문자열만 셈), `presentSession`이 실제 `AppModel.presentSession`을 불러 S05가 뜨는지
- book-detail-start: 시작 404 뒤 `startReadingError`가 남는지(버튼 줄이 안 보여 영향 없음)
- book-detail-start: V15·V16의 대조군(`LibraryView`)은 구현 전에도 통과한다(spec "지금도 맞음")
