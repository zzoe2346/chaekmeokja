# Report: iOS 디자인 시스템 컴포넌트 7종

plan: [plan.md](plan.md) · Stack: #161~#166, #173

Stopped: none
Reviewed: 2026-11-17

## Read first
- slice: 이번 스택은 사람이 시뮬레이터 컴포넌트 보기에서 모양을 본 뒤 머지했다(지휘 세션 요청). 사람이 본 뒤 한글 줄바꿈과 긴 문장 예시를 고치는 층(korean-line-break)을 더했다.

## Assumptions
- button-sentence-card: 보조 버튼은 `.borderedProminent`에 `surface` 틴트와 `ink` 글자로 만든다 (`.bordered`는 면이 틴트 옅은 색이라 design-system.md와 다름)
- button-sentence-card: SentenceCard에 spec 표에 없는 `header`(머리말, 선택)를 더했다 (design-system.md "SentenceCard" 머리말)
- slice: 누르는 동작(V12, V23, V24, V25)은 뷰 탐색 라이브러리 없이 컴포넌트의 `Parts` 순수 값에 담긴 동작 클로저를 불러 확인한다 (spec `Dependencies: none`, 접근성 문구를 순수 함수로 두는 spec 방식을 넓힘)
- slice: 캔버스 v2-CaptureBlur의 흐린 사진 안내는 카메라 위 어두운 유리 카드지만, WarningCard는 `design-system.md`대로 `warning-tint` 면으로 만든다 (보드와 다르면 design-system.md를 따름)
- slice: WarningCard 문구는 보드에서 가져온다. 흐림 "흐리게 찍혔어요" / "다시 찍을까요?", 인식 실패 "글자를 잘 읽지 못했어요" / "사진이 흐려서 표시한 문장을 찾지 못했어요. 어떻게 할까요?" (spec에 문구 없음)

## Changes
- korean-line-break: 문장 글자를 단어 단위로 끊으려고 `SentenceText`(`UILabel`, `lineBreakStrategy = .hangulWordPriority`, `UIViewRepresentable`)를 더하고 SentenceCard 본문, SelectRow 문장, ActionCard 문구와 출처를 이것으로 그린다. 단어 사이에 U+2060(단어 이음)을 넣는 방법은 실제 앱에서 여전히 "시 / 작하게"로 끊겨 버렸다. spec "한글 줄바꿈" 줄을 이 방식으로 고쳤다(사람 승인 "고치고 머지")
- korean-line-break: `UILabel`은 SwiftUI 첫 줄 기준선을 주지 않아 SelectRow 줄 맞춤을 `.firstTextBaseline`에서 `.top`으로 바꿨다
- korean-line-break: 컴포넌트 보기 긴 문장 예시를 지어낸 113자 문장으로 바꿨다(41~90자 칸에 들던 85자 문장). 테스트가 읽도록 `ComponentGallery.Sample`을 `public`으로 열었다(`#if DEBUG` 안)
- component-gallery: `docs/dev/roadmap.md`에 이 기능 줄(IOS, SEO-26)이 없어 로드맵 상태 칸을 고치지 않았다
- component-gallery: 갤러리 오른쪽 위에 화면 모드(시스템, 라이트, 다크)와 가장 큰 글자 전환 메뉴를 더했다(spec에 없음, 사람 확인을 돕는 디버그 전용)
- action-warning-card: WarningCard는 보조 동작 목록 대신 `onSecondary(Secondary)` 하나를 받는다. 어떤 보조 버튼이 있는지는 `kind`가 정한다(spec 표 "보조 동작 목록"과 다름, 화면이 버튼 묶음을 바꿀 수 없게)
- review-parts: PhotoCell에 spec 표에 없는 `onTap`을 더했다(V23 "동작 1번"을 받을 곳)
- tokens: spec Decisions대로 앱 `AccentColor`를 `brand`와 같은 4값으로 맞췄다(Touches 밖, 앱 Resources)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| tokens: V1이 `DSColor` 값이 같은 이름의 토큰에서 나왔는지 보지 않음 | Medium | kept | 테스트만 없는 것. `DSColor`는 한 줄씩 `DSColorToken.x.color`로 이어 결과가 같음 | tokens |
| tokens: 시스템 색 9개 매핑을 값으로 보지 않음 | Medium | kept | spec V2 범위가 커스텀 6개. 매핑은 design-system.md 색 표와 리뷰가 대조함 | tokens |
| tokens: 에셋이 없으면 `.label`로 조용히 대체 | Low | kept | V2가 에셋 누락을 잡음 | tokens |
| tokens: `sentenceMuted` 색을 쓰는 쪽이 입힘 | Low | kept | 단위 3 SelectRow에서 `inkSecondary`를 입힘 | tokens |
| button-sentence-card: 보조 버튼 면이 `surface`가 아니라 `ink` 옅은 색 | Medium | fixed | design-system.md "Button" 보조 버튼은 `surface` 면 | button-sentence-card |
| button-sentence-card: V22가 모양 값만 보고 뷰에 적용되는지 보지 않음 | Medium | kept | 테스트만 없는 것. 모양은 컴포넌트 보기에서 사람이 봄 | button-sentence-card |
| button-sentence-card: 가장 큰 글자에서 버튼 접힘을 시스템 버튼에 맡김 | Medium | kept | V6가 높이와 너비를 잼. 잘림은 사람 확인(App-only) | button-sentence-card |
| button-sentence-card: 뷰가 `Parts`의 줄 수와 전체 보기를 그리는지 테스트가 안 봄 | Medium | kept | plan의 `Parts` 방식. 뷰는 `Parts` 값만 그림 | button-sentence-card |
| button-sentence-card: `DSPartAction`이 `Sendable`이 아님 | Low | kept | `@MainActor` 안에서만 씀 | button-sentence-card |
| review-parts: "나누기" 버튼의 누르는 곳이 44pt보다 작아 주변을 누르면 행 선택이 바뀜 | Medium | fixed | 라벨 안에 44pt frame과 contentShape를 둠 | review-parts |
| review-parts: 행의 탭과 안쪽 "나누기" 버튼이 겹치는지 테스트가 안 봄 | Medium | kept | SwiftUI는 안쪽 Button이 먼저 받음. 사람이 컴포넌트 보기에서 눌러 봄 | review-parts |
| review-parts: VoiceOver 사용자 지정 동작이 뷰에 붙는지 테스트가 안 봄 | Medium | kept | `Parts.accessibilityActions`를 뷰가 그대로 씀. 사람 확인 | review-parts |
| review-parts: 선택된 묶음만 가로 여백이 달라 글자가 움직임 | Low | fixed | 묶음이면 늘 같은 여백 | review-parts |
| review-parts: PhotoCell 접근성 라벨에 안내 문구까지 넣음 | Low | kept | 동작 같음 | review-parts |
| action-warning-card: `warning` 글자와 `warning-tint` 면 대비를 재지 않음 | Medium | kept | tokens.json 값으로 잼: 5.43, 8.13, 7.04, 8.51(라이트, 다크, 각 대비 증가) | action-warning-card |
| action-warning-card: `brand` 머리말과 `brand-tint` 면 대비를 재지 않음 | Medium | kept | tokens.json 값으로 잼: 5.40, 6.15, 6.63, 6.37 | action-warning-card |
| action-warning-card: 고르는 해보기 카드 VoiceOver 라벨에 출처 문장이 빠짐 | Medium | fixed | 라벨에 머리말, 문구, 출처, 선택 상태를 넣음 | action-warning-card |
| action-warning-card: 테스트가 `body`와 `Parts`의 연결을 안 봄 | Low | kept | plan의 `Parts` 방식. 사람이 컴포넌트 보기에서 눌러 봄 | action-warning-card |
| component-gallery: 갤러리의 쓰지 않는 상태 | Low | fixed | 지움 | component-gallery |
| component-gallery: "가장 큰 글자"를 끄면 글자 크기가 기본으로 고정됨 | Low | fixed | 끄면 시스템 글자 크기를 따름 | component-gallery |
| component-gallery: 갤러리 테스트가 Release 구성에서 컴파일되지 않음 | Low | kept | 테스트 계획은 디버그로 돎(spec Decisions) | component-gallery |
| component-gallery: 갤러리 칸이 눌러도 상태가 바뀌지 않음 | Low | kept | 칸은 상태별 고정 예시. 누르기는 각 컴포넌트 테스트가 봄 | component-gallery |
| korean-line-break: spec은 `UILabel`로 감싸지 않는다고 했는데 감쌈 | Medium | fixed | 사람이 본 뒤 단어 단위 줄바꿈을 요청. spec 줄을 고침 | korean-line-break |
| korean-line-break: 제안 너비가 무한이면 무한 너비를 돌려줌 | Medium | fixed | 유한 값일 때만 제안 너비를 씀 | korean-line-break |
| korean-line-break: 4줄 제한과 말줄임이 `UILabel`에서 실제로 되는지 테스트가 안 봄 | Medium | kept | 실제 앱 화면을 찍어 4줄과 "…", "전체 보기"를 봄. 사람 확인 | korean-line-break |
| korean-line-break: 가장 큰 글자와 굵기가 SwiftUI `Text` 때와 같은지 장담 못 함 | Medium | kept | `\.dynamicTypeSize`를 따라 글꼴을 다시 만듦. 사람 확인 | korean-line-break |
| korean-line-break: 다크와 대비 증가 색이 `UILabel`에 닿는지 테스트가 안 봄 | Medium | kept | 동적 `UIColor`를 씀. 사람 확인 | korean-line-break |
| korean-line-break: SelectRow 체크 아이콘과 첫 줄 세로 위치가 달라질 수 있음 | Low | kept | 실제 앱 화면에서 맞음. 큰 글자는 사람 확인 | korean-line-break |
| korean-line-break: 그릴 때마다 `attributedText`를 다시 만듦 | Low | kept | 지금 쓰는 곳은 짧은 목록 | korean-line-break |

## Not tested
- korean-line-break: 사람 확인. 한글 단어 단위 줄바꿈은 실제 앱 화면을 찍어 봤을 뿐 테스트가 없다(긴 문장이 단어 사이에서 끊기고, 서재 카드가 4줄과 "…"와 "전체 보기"). 다크, 대비 증가, 가장 큰 글자에서 `SentenceText`의 글자 크기와 색, VoiceOver 읽기는 보지 못했다
- component-gallery: V20은 칸 이름만 본다. 칸 안의 뷰가 이름대로의 상태인지는 사람이 본다
- component-gallery: App-only 출시 빌드 확인. Release 시뮬레이터 빌드 실행 파일에 `nm`으로 `ComponentGallery` 기호 0개(대조: `SelectRow` 기호 110개), `strings`로 "컴포넌트 보기" 0개. 테스트가 아니라 한 번 돌린 명령이다
- component-gallery: 사람 확인 필요. 시뮬레이터 패널 접근이 허락되지 않아 컴포넌트 보기 화면을 찍지 못했다. 앱을 띄워 첫 화면에 "컴포넌트 보기" 버튼이 있는 것만 봤다. 볼 것: 라이트, 다크, 대비 증가, 투명도 줄이기, 가장 큰 글자(갤러리 오른쪽 위 메뉴에 화면 모드와 가장 큰 글자 전환), 버튼 글자 잘림, 한글 줄바꿈, 선택 행의 "나누기"와 행 누르기
- action-warning-card: WarningCard 제목과 설명 문구, "직접 입력하기"와 "그대로 쓰기"가 맞는 동작을 부르는지, 목록용 카드가 실제 뷰에서 눌리지 않는지
- review-parts: 실제 뷰 누르기(행과 나누기 버튼 겹침, 셀 전체 누르기), VoiceOver 사용자 지정 동작, 색과 글자 스타일, 진행 막대의 실제 비율과 4pt 높이. 사람이 컴포넌트 보기에서 본다
- button-sentence-card: 버튼 면과 글자 색, 캡슐이 실제로 그려지는지, 보조와 유리 버튼의 가장 큰 글자 크기, `Parts`가 뷰에 이어지는지(줄 수, 큰따옴표, 전체 보기, 출처 한 줄과 두 줄 전환). 사람이 컴포넌트 보기에서 본다
- button-sentence-card: 한글 단어 단위 줄바꿈. SwiftUI `Text`에 그 설정이 없어(iOS 26 SDK에서 찾음) 시스템 기본으로 두었다. korean-line-break 층에서 고쳤다
- tokens: `SentenceStyle`의 글꼴·줄 간격 값, 시스템 색 9개 매핑, `AccentColor`와 `brand`가 같은지(지금은 같은 파일)
