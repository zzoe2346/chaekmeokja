# Report: 서재와 문장 탭 새 모양, 복습 카드 시트, 탭 바 유지

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

- slice: 고칠 머지된 테스트 RVW-03 V39는 준비가 아니라 판정 줄(`header == "오늘의 복습"` 두 곳)이 새 동작과 부딪힘. 폴더 없는 PR은 판정 줄을 바꾸므로 사람이 봐야 함
- build: #255(V39 머리 판정 두 줄 지움, V9가 새 값 판정)는 사람 말("진행해")로 머지됨

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

- book-covers: 시안에 없는 표지 색 2개는 `#6b3f5e`(자두), `#3d5f66`(청록 회색). 다크는 조금 밝게, 대비 증가는 조금 어둡게. 6색 모든 변형이 흰 글자 대비 5.1 이상 (spec Deferred)
- book-covers: 표지 색 에셋은 DesignSystem `Colors.xcassets`에 `book-cover-1`~`6`으로 둠 (spec은 "앱 asset"이라 했지만 토큰과 에셋은 DesignSystem이 맡음)
- sentence-cards: 문장 글자는 spec의 `SentenceText` 대신 `.sentenceStyle(.sentence)` (`SentenceText`는 DesignSystem 안 타입이라 앱에서 못 씀, 지금 줄과 같은 글자)
- book-covers: `BookCover`는 컴포넌트 보기(갤러리)에 넣지 않음 (갤러리 테스트의 7종 목록 밖, 서재에서만 씀)

- slice: 보이는 "모두 보기"는 새 이름 `showsAllReadingButton`, `allReadingBooksText`("읽는 책 N권 모두 보기")는 그대로 두고 VoiceOver 라벨로 씀 (머지된 LIB-01 V23이 그 문구를 판정)
- slice: 오늘의 문장 카드 값은 `LibraryModel.todayCard`로 모음 (V4가 뷰 없이 칸 이름과 따옴표 문장을 확인하려면 모델 이름이 필요)
- slice: 대비 계산 함수를 DesignSystem에 공개로 둠 (V6 대조군이 계산 함수를 부름)
- slice: screens.md 고치기는 마지막 단위에 둠 (화면 문서를 한 번에 맞춤)

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 서재 모델 주석에 옛 칸 이름 "최근에 먹은 문장" | Low | fixed | 주석만 "최근 문장"으로 | library-today |
| 오늘의 문장 칸 이름이 Section 머리가 아니라 카드 안 | Low | kept | 시안 D-Merged가 카드 안에 둠, VoiceOver 버튼 하나와 맞음 | library-today |
| 접근성 라벨에 문장 본문 | Low | kept | 화면과 VoiceOver에만, 로그 없음(데이터노출 아님) | library-today |
| 표지 누름과 VoiceOver 묶음을 확인하는 테스트 없음 | Medium | kept | 결과가 틀려도 데이터는 같음, 기기에서 볼 것에 있음 | book-covers |
| 모두 보기 쪽 사이 같은 책이 두 번 오면 ForEach id 겹침 | Low | fixed | 받은 책 안에서도 겹침을 거름 | book-covers |
| 모두 보기 누르는 폭이 44pt 미만일 수 있음 | Low | fixed | 최소 폭·높이 44pt와 contentShape | book-covers |
| 모두 보기 실패 때 조용히 끝남 | Low | kept | 이 층 전부터 있던 동작, 다시 누를 수 있음 | book-covers |
| 표지 색 에셋이 없으면 darkGray로 넘어감 | Low | kept | DSColor 토큰과 같은 방식, 에셋은 이 층에서 6개 모두 넣음 | book-covers |
| 목록 칸 머리 안 버튼이 눌리는지 테스트 없음 | Low | kept | 기기에서 볼 것 | book-covers |
| 카드 여백 20/18, 줄 위아래 5가 토큰 밖 숫자 | Low | kept | 시안 D-Merged 값, 정책 숫자 아님, 맞는 간격 토큰 없음 | sentence-cards |
| 카드 누름 강조가 plain 스타일로 사라짐, 누름 테스트 없음 | Low | kept | 기기에서 볼 것 | sentence-cards |
| 로그아웃 때 시트에 앞 사용자 카드가 남나(권한) | Low | kept | `reviewCard`를 비우면 시트가 닫힘, V14가 확인 | review-sheet |
| X와 확인이 같은 `close()`라 테스트가 둘을 가르지 못함 | Low | kept | 두 버튼 모두 뷰에서 `close()`를 부름, 결과가 같음 | review-sheet |
| V15 글자 검사가 `toolbarVisibility`나 다른 공백 꼴을 못 잡음 | Low | kept | spec이 `git grep` 글자 일치로 정함, 지금 다른 꼴 없음 | tab-bar |
| 계정 삭제 흐름 중 탭 바로 다른 탭에 나갈 수 있음 | Low | kept | 시안 Decide-TabBar 결정, 삭제는 마지막 확인 단계에서만 | tab-bar |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->

- slice: V16의 두 `git grep`은 main에서도 이미 0줄 (지금 서재에 "다시 보기", 문장 탭에 "“" 글자가 없음). 되돌아오는 것만 막음
- slice: V11, V13, V14의 회귀 부분은 머지된 테스트라 구현 전에도 통과
- library-today: V1~V4는 모델만 확인함. 뷰가 `sections` 순서대로 그리는지, 카드 누름이 `openTodayReview()`에 이어졌는지, VoiceOver, 글자 크기별 줄 제한은 기기에서 봄
- library-today: `.pending`이 `visiblePending` 기준으로 빠지는 경계(펼침 전후)는 테스트 없음
- book-covers: 뷰가 가로 줄을 그리는지, `dynamicTypeSize`가 `coverLayout`으로 이어지는지, 표지 누름이 S15로 가는지 확인 안 함. V8은 정적 함수만
- book-covers: 팔레트 색이 시안 값과 같은지는 확인 안 함(V6은 대비만). 받은 2권의 "문장 N"도 확인 안 함
- sentence-cards: 카드 모양(여백, 모서리, 배경, 4줄, 구분선 숨김, 다크·대비 증가·큰 글자)과 카드 누름으로 S13 열기는 확인 안 함
- sentence-cards: V16은 리터럴 `"“"`만 잡음. `\u{201C}`로 넣은 따옴표는 못 잡음
- review-sheet: `.sheet`를 `.fullScreenCover`로 되돌려도 테스트는 통과함. 큰 시트, 드래그 표시, 실제 밀어 닫기 손짓, 시트 안 push는 기기에서 봄
- tab-bar: S15·S17·계정 삭제에서 탭 바가 실제로 보이는지, 목록 끝을 가리지 않는지, screens.md 문구는 테스트 없음
