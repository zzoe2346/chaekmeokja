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
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->

- slice: V16의 두 `git grep`은 main에서도 이미 0줄 (지금 서재에 "다시 보기", 문장 탭에 "“" 글자가 없음). 되돌아오는 것만 막음
- slice: V11, V13, V14의 회귀 부분은 머지된 테스트라 구현 전에도 통과
- library-today: V1~V4는 모델만 확인함. 뷰가 `sections` 순서대로 그리는지, 카드 누름이 `openTodayReview()`에 이어졌는지, VoiceOver, 글자 크기별 줄 제한은 기기에서 봄
- library-today: `.pending`이 `visiblePending` 기준으로 빠지는 경계(펼침 전후)는 테스트 없음
