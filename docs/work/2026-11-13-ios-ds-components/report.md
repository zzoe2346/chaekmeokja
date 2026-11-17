# Report: 디자인 시스템 컴포넌트와 토큰 정리

plan: [plan.md](plan.md) · Stack: #325~#331 (stack #332)

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: 2026-11-17
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->
- slice: 단위가 여섯 개다. 버튼·토큰(2, 4)과 컴포넌트(1, 3)는 서로 기다리지 않아 폴더를 둘로 나눴어야 했다. 같은 파일(ReviewView, CaptureView, SummaryView, BookDetailView)을 고쳐 한 스택으로 둔다
- 1: 분석 실패(`failed`) 사진도 `WarningCard(.unreadable)`라 "사진이 흐려서 표시한 문장을 찾지 못했어요"가 나온다(spec이 `lowOcr`·`failed`를 한 카드로 묶음). 실패 문구를 따로 둘지 정할 것

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- slice: spec `screens:` 보드는 캔버스에서 다시 읽지 않았다. /design이 같은 날 읽고 버전을 적었고, 시안과 다른 점이 spec에 있다
- slice: V10·V12·V16은 여러 화면에 걸친 셈이라 그 셈이 처음 맞는 단위 2에 모은다(Review "저장", Summary, MySentences 버튼 포함)
- slice: V14의 `Color.accentColor` 0번은 책 상세 칩을 지우는 단위 3 뒤 단위 4에 둔다
- 1: spec의 `ReviewModel.progress: ReviewProgress?`는 이미 있는 서버 `progress` 속성과 APIClient `ReviewProgress` 타입과 겹쳐 `digestProgress: ReviewDigestProgress?`로 이름을 바꿨다

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->
- 1: spec "고칠 머지된 테스트: 없음"은 copy-tidy 머지 전에 쓰였다. 그 뒤 머지된 대조군 `SameWordsSourceTests` V9(`Button("건너뛰기")`)·`FailureCopyTests` V16(`Text("소화 중")`)이 부딪혀 옛·새 모양을 둘 다 받게 고친 폴더 없는 PR #324를 먼저 머지한다

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->
| 1: `failed` 사진에도 "흐려서" 문구 | Medium | kept | spec Design이 `lowOcr`·`failed`를 한 `WarningCard(.unreadable)`로 정했다. 500·데이터 어긋남이 아니라 문구 문제. Read first | 1 |
| 1: `onSecondary`의 `.useAsIs: break`가 늘어난 보조 버튼을 조용히 삼킴 | Low | kept | `.unreadable`에 나오지 않는 값. 보조 목록은 V1이 본다 | 1 |
| 1: "소화 중" 카드와 위 업로드 띠(전체 너비) 모양이 다름 | Low | kept | 업로드 띠는 DS 컴포넌트가 없어 spec이 그대로 둠. 시뮬레이터 QA | 1 |
| 1: V2 대조군 `manualInputButton`은 선언 줄만으로 통과 | Low | kept | spec 문구대로. 한도 판정은 `ReviewManualInputTests` | 1 |
| 2: 원본 보기 다크 환경에서 `dsPrimary` 흰 캡슐·유리 글자가 읽히는지 | Medium | kept | spec Decisions가 다크 환경으로 같은 모양을 내기로 함. 그림은 시뮬레이터 QA | 2 |
| 2: 흐림 카드 `onSecondary`가 값을 버림, 썸네일 없어짐 | Medium | kept | `.blurry` 보조는 `.useAsIs` 하나. 썸네일 제거는 spec Decisions | 2 |
| 2: V16이 ReadingView 상한 2번만 셈 | Medium | kept | 코드는 두 버튼에 각각 붙음. 판정을 좁히면 spec 줄을 넘는다 | 2 |
| 2: `topBarContent` 상한이 닫기·손전등·제목에도 걸림 | Low | kept | spec이 HStack에 걸기로 함 | 2 |
| 2: 위 띠 "완료" 글자가 `.body` semibold에서 `dsGlass`의 `.headline`으로 | Low | kept | DS 버튼 글자로 맞춤 | 2 |
| 2: `.buttonStyle(.bordered)` → `.dsText()`로 내 문장 풀다운 모양 바뀜 | Low | kept | spec Decisions | 2 |
| 2: V11 크기 검사는 `tapMin` 프레임으로 늘 통과, V12 다크 환경은 위치를 안 봄 | Low | kept | 값 판정은 맞음 | 2 |
| 3: 칩 `brand` 글자 + `brandTint` 면 대비를 재지 않음 | Medium | kept | `design-system.md` 칩 규칙과 보고서 캔버스 "이후"의 조합. 대비는 시뮬레이터 QA(대비 증가 포함) | 3 |
| 3: `StatusChip`에 줄 제한 없음, 큰 글자에서 칩 줄바꿈 | Medium | kept | 이전과 같은 동작. 서재는 큰 글자에서 칩을 아래로 내린다 | 3 |
| 3: 통계 값이 일반 크기에서 최대 40% 줄어듦 | Low | kept | spec Decisions `minimumScaleFactor(0.6)` | 3 |
| 3: V8 대조군이 시뮬레이터 글꼴에 달림 | Low | kept | 지금 시뮬레이터에서 통과. 깨지면 대조군 문제 | 3 |
| 3: 리뷰 때 `StatusChip.swift`가 추적되지 않음 | Low | fixed | 구현 커밋에 넣음 | 3 |
| 4: 20pt 카드가 `DSRadius.lg`(16)로 겉모습이 조금 바뀜 | Low | kept | spec 모서리 표대로. 규칙 "본문 카드 16pt" | 4 |
| 4: 가린 이메일 줄 글자가 `.footnote` → `.subheadline` | Low | kept | spec 두 줄 행 규칙. 화면 표시용, 로그에 나가지 않음 | 4 |
| 4: `.regularMaterial` 아래 띠 모서리도 `lg` | Low | kept | spec 모서리 표 | 4 |
| 5: 책 추가 닫기가 시스템 닫기 모양으로 바뀜, 버리기 확인은 V17이 보지 않음 | Low | kept | 분기와 확인창은 그대로. 버리기 확인은 edit-flow의 머지된 테스트가 본다 | 5 |
| 5: 닫기 이름 셈이 3줄 안 다른 뷰의 이름도 받음 | Low | kept | spec 문구대로. 지금 8곳 모두 바로 아래 줄 | 5 |
| 6: WarningCard 절 `disabledSecondaries` 줄이 해결 버튼 하위 항목을 끊음 | Low | fixed | 하위 항목 뒤로 옮김 | 6 |
| 6: "다음 사진" 줄이 지워져도 V19 `glassProminent` 0번은 통과 | Low | kept | spec 문구대로. 줄은 지금 있음 | 6 |

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- 1: V5는 `ProgressBanner(` 문자열만 센다. `digestProgress`의 `done`·`total`을 바꿔 넘겨도 통과
- 1: V2는 `onSecondary`가 `.typeManually`→`startManualInput()`으로 이어지는지 보지 않는다
- 1: 꺼진 보조 버튼이 실제로 눌리지 않는지는 `parts.isEnabled`와 `.disabled(` 문자열까지만 본다
- 1: `digestProgress`가 `failed`를 소화로 세는 것은 새 테스트가 보지 않는다
- 2: V3, V10, V12, V16은 소스 문자열만 센다. 수정자가 맞는 뷰에 붙었는지, 다크 흰 캡슐·흐림 카드 배치·큰 글자 상한 동작은 App-only
- 2: V11은 틴트 값만 본다. 카드와의 대비는 시뮬레이터 QA
- 2: V3 대조군(흐림 점수)은 기존 모델 동작이라 화면을 잘못 바꿔도 통과
- 3: V7, V9는 소스 문자열만 센다. 칩 색, 라벨이 실제로 같은 선인지, 다크·큰 글자 모양은 App-only
- 3: V8은 `SummaryStatView` 하나씩만 잰다. `.bottom` 정렬과 접근성 크기 세로 쌓기는 재지 않는다
- 3: `StatusChip.body`가 `parts` 값을 그대로 쓰는지는 보지 않는다
- 4: V15는 둘째 줄이 `inkSecondary`인지 보지 않는다(줄 간격·글자 크기만)
- 4: V14는 그 네 표기만 센다. `.foregroundColor(.secondary)` 같은 다른 표기는 잡지 않는다(지금 Features에 없음)
- 4: V13은 `DSRadius.sm`·`.lg`가 맞는 자리에 쓰였는지, 해보기 카드 배경이 `brandTint`인지 보지 않는다
- 5: V18은 문자열만 본다. 작은 제목으로 그려지는지, 책 상세가 `isRoot == false`·`bookId`로 여는지(호출부)는 보지 않는다
- 5: V17은 VoiceOver가 실제로 "닫기"로 읽는지 보지 않는다
- 6: V19는 문구가 문서에 있는지만 본다. 의도한 절에 들어갔는지, 코드와 맞는지는 보지 않는다
