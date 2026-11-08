# Report: 앱 시작, 로그인, 서재 화면

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: Apple nonce는 시도마다 32바이트 난수, 메모리에만, Apple에는 SHA-256 16진수 (spec Decisions)
- design: 서재 캐시(문장 본문)를 사용자별 파일, `completeUntilFirstUserAuthentication`, 로그아웃에 지움 (spec Decisions)
- design: 외 1개는 spec Decisions(책 추가 버튼 요청 중 꺼짐)
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 있던 `SessionTestSupport`의 `login(appleIdentityToken:)` 호출은 단위 2의 `준비 고침` 커밋으로 `login(apple:)`로 바꾼다. 판정 줄이 없는 도우미라 `/ship` 검사 2가 NOTE로 본다 (테스트 커밋은 있던 줄을 지울 수 없음)
- slice: V15(로그아웃 이벤트에 캐시·둔 agreements 지우기)는 `LibraryCache`가 처음 생기는 단위 4에 둔다. 상태 바꾸기만은 단위 1부터 있다 (위험: 인증)
- slice: V34(비밀 값이 상태 문자열에 없음)는 V7·V15·V25가 모두 있는 단위 4에 둔다 (위험: 데이터노출)
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
